import SwiftUI

/// The words of the hand-in form. One message per refusal, none that says which of the code's three reasons it was.
enum HandInText {
    static func issue(_ issue: HandInIssue, length: Int) -> String {
        switch issue {
        case .categoryMissing: "Elige qué es."
        case .descriptionShort: "Cuéntanos un poco más: escribe al menos \(HandInForm.descriptionRange.lowerBound) caracteres (llevas \(length))."
        case .descriptionLong: "Son demasiados caracteres: el máximo es \(HandInForm.descriptionRange.upperBound)."
        case .placeMissing: "Elige el edificio donde lo encontraste."
        case .foundInTheFuture: "Esa fecha todavía no llega."
        case .foundTooLongAgo: "Solo recibimos objetos encontrados en los últimos 30 días."
        case .codeShape: "El código tiene 8 caracteres y no usa 0, O, 1, I ni L. Revisa el que te dio Recepción."
        // One text for wrong, expired and used: the service does not say which, and neither do we.
        case .codeRejected: "Ese código no sirve: puede estar mal escrito, haber vencido o ya haberse usado. Pide uno nuevo en Recepción."
        case .server(let message): message ?? "Revisa este dato."
        }
    }

    static func refusal(_ problem: LostFoundProblem) -> String {
        switch problem {
        case .offline: "Sin conexión. Tu entrega no se envió; lo que escribiste sigue aquí."
        case .unavailable: "Objetos perdidos no está disponible por ahora. Tu entrega no se envió."
        case .busy(let seconds): "El servicio está ocupado. Vuelve a intentarlo en \(LostFoundProblem.wait(seconds))."
        case .throttled: "Demasiados intentos con el código. Vuelve a intentarlo en unos minutos."
        case .forbidden: "Tu cuenta no puede entregar objetos. Si crees que es un error, escribe a TI."
        case .signedOut: "Tu sesión terminó. Vuelve a entrar para entregar."
        default: "No pudimos enviar tu entrega. Puedes intentarlo otra vez."
        }
    }

    /// Said once, when the wait begins: a countdown read aloud each second would make the form unusable with VoiceOver.
    static func waiting(_ seconds: Int) -> String { "Demasiados intentos con el código. Vuelve a intentarlo en \(LostFoundProblem.wait(seconds))." }

    static func note(for state: HandInState) -> (kind: InlineMessage.Kind, text: String)? {
        switch state {
        case .checking: (.info, "Estamos revisando si tu entrega llegó…")
        case .notSent: (.error, "No vemos tu entrega en la lista. Lo que escribiste sigue aquí: puedes enviarla otra vez.")
        case .unsure: (.info, "No pudimos saber si tu entrega llegó. Mira Entregados antes de enviarla otra vez.")
        case .editing(_, let problem?): (.error, refusal(problem))
        default: nil
        }
    }
}

/// Handing an object in. The code is the last field: Reception gives it when the object is handed over, and it is
/// spent by a send, so everything else is right before it is typed. What was written stays through every refusal.
struct HandInSheet: View {
    let lost: LostFoundModel
    let model: HandInModel
    /// Closes the sheet; `seeHandedIn` is true when the person asked to see what they handed in.
    let onClose: (_ seeHandedIn: Bool) -> Void

    @State private var form: HandInForm
    @State private var asking = false
    @State private var spaces: Spaces = .none
    @State private var oldest: Date
    @State private var newest: Date
    @Environment(\.dynamicTypeSize) private var typeSize
    /// VoiceOver goes to the first error when a send is refused: the field order of the screen, the code last.
    @AccessibilityFocusState private var focusedIssue: HandInField?

    enum Spaces: Equatable { case none, loading, loaded([FloorSpace]), failed }

    init(lost: LostFoundModel, model: HandInModel, now: Date = AppClock.now(), form: HandInForm? = nil, onClose: @escaping (_ seeHandedIn: Bool) -> Void) {
        self.lost = lost
        self.model = model
        self.onClose = onClose
        _form = State(initialValue: form ?? HandInForm(foundAt: now))
        // A minute of margin: the date at the lower end must still be inside the 30 days when it is sent.
        _oldest = State(initialValue: now.addingTimeInterval(-HandInForm.longestAgo + 60))
        _newest = State(initialValue: now)
    }

    private var buttonHeight: CGFloat { typeSize.isAccessibilitySize ? 76 : KMetrics.buttonHeight }
    private var working: Bool { model.state == .sending || model.state == .checking }
    private var locked: Bool { working || model.state == .sent || model.state == .unsure }
    private var dirty: Bool { !form.trimmedDescription.isEmpty || !form.normalizedCode.isEmpty }
    private var issues: [HandInField: HandInIssue] { if case .editing(let found, _) = model.state { found } else { [:] } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if model.state == .sent { sent } else { fields }
            }
            .padding(KMetrics.screenPadding)
        }
        .background(KColor.background)
        .interactiveDismissDisabled(working || (dirty && model.state != .sent && model.state != .unsure))
        .confirmationDialog("¿Descartar lo que escribiste?", isPresented: $asking, titleVisibility: .visible) {
            Button("Descartar", role: .destructive) { onClose(false) }
            Button("Seguir escribiendo", role: .cancel) {}
        } message: { Text("Lo que escribiste no se guarda si cierras.") }
        .task { await lost.loadOptions() }
        .task(id: form.floorCode) { await loadSpaces() }
        // One tick a second while the wait lasts; it ends by itself.
        .task(id: model.state == .waiting) {
            guard model.state == .waiting else { return }
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(1)); model.tick() }
        }
        .onChange(of: form) { _, _ in model.edit() }
        .onChange(of: model.state) { _, state in
            guard case .editing(let found, _) = state, !found.isEmpty else { return }
            let order: [HandInField] = [.category, .description, .place, .foundAt, .code]
            focusedIssue = order.first { found[$0] != nil }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            Text("Entregar un objeto").font(KType.subject).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button {
                if dirty && model.state != .sent && model.state != .unsure { asking = true } else { onClose(false) }
            } label: {
                Image(systemName: "xmark").font(KType.rowTitle).foregroundStyle(KColor.text).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            // Closing does not stop a send under way: the object would arrive anyway, so it waits for the answer.
            .disabled(working)
            .accessibilityLabel("Cerrar")
        }
    }

    // MARK: Fields

    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Cuéntanos qué encontraste y dónde. Solo Recepción lee la descripción: no escribas nombres, números ni nada impreso en un documento.")
                .font(KType.body).foregroundStyle(KColor.textSoft)
            field("Qué es", .category) { categoryMenu }
            field("Descríbelo con tus palabras", .description) { descriptionEditor }
            field("Dónde lo encontraste", .place) { placeMenus }
            field("Cuándo", .foundAt) {
                DatePicker("Cuándo", selection: $form.foundAt, in: oldest...newest, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "es_CO"))
                    .disabled(locked)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            field("Código de Recepción", .code) { codeField }
            status
            actions
        }
    }

    private func field<Content: View>(_ title: String, _ field: HandInField, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(KType.fieldLabel).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
            content()
            if let issue = issues[field] {
                Text(HandInText.issue(issue, length: field == .description ? form.trimmedDescription.utf16.count : 0))
                    .font(KType.meta).foregroundStyle(KColor.error).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityFocused($focusedIssue, equals: field)
            }
        }
    }

    private var categoryMenu: some View {
        PickerField(
            placeholder: "Elige qué es", value: lost.categoryOptions.first { $0.code == form.categoryCode }?.name,
            options: lost.categoryOptions.map { ($0.code, $0.name) }, failed: lost.categories == .failed, disabled: locked,
            retry: { Task { await lost.loadOptions() } }
        ) { form.categoryCode = $0 }
    }

    private var descriptionEditor: some View {
        VStack(alignment: .trailing, spacing: 4) {
            TextEditor(text: $form.description)
                .font(KType.body)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: typeSize.isAccessibilitySize ? 200 : 110)
                .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous).stroke(KColor.border))
                .disabled(locked)
                .accessibilityLabel("Descríbelo con tus palabras")
            let length = form.trimmedDescription.utf16.count
            Text("\(length) de \(HandInForm.descriptionRange.upperBound)")
                .font(KType.label)
                .foregroundStyle(length > HandInForm.descriptionRange.upperBound ? KColor.error : KColor.textSoft)
        }
    }

    private var selectedBuilding: Building? {
        guard case .loaded(let all) = lost.buildings else { return nil }
        return all.first { $0.code == form.buildingCode }
    }

    private var placeMenus: some View {
        VStack(spacing: 8) {
            PickerField(
                placeholder: "Elige el edificio", value: selectedBuilding?.name,
                options: lost.buildingOptions.map { ($0.code, $0.name) }, failed: lost.buildings == .failed, disabled: locked,
                retry: { Task { await lost.loadOptions() } }
            ) { code in
                form.buildingCode = code
                form.floorCode = nil
                form.spaceCode = nil
            }
            if let building = selectedBuilding, !building.floors.isEmpty {
                PickerField(
                    placeholder: "Piso (opcional)", value: building.floors.first { $0.code == form.floorCode }?.name,
                    options: building.floors.sorted { $0.level < $1.level }.map { ($0.code, $0.name) }, failed: false, disabled: locked,
                    clearTitle: "Sin piso", retry: {}
                ) { code in
                    form.floorCode = code
                    form.spaceCode = nil
                }
            }
            if form.floorCode != nil {
                spaceMenu
            }
        }
    }

    @ViewBuilder
    private var spaceMenu: some View {
        switch spaces {
        case .none, .loading:
            HStack(spacing: 8) { ProgressView(); Text("Leyendo los espacios del piso…").font(KType.meta).foregroundStyle(KColor.textSoft) }
                .frame(minHeight: 44)
        case .failed:
            // The space is optional: without the map's list the form goes on with the floor.
            HStack {
                Text("No pudimos leer los espacios de este piso. Puedes seguir sin elegir uno.").font(KType.meta).foregroundStyle(KColor.textSoft)
                Button("Reintentar") { Task { await loadSpaces() } }.font(KType.meta).tint(KColor.action).frame(minHeight: 44)
            }
        case .loaded(let all):
            PickerField(
                placeholder: "Espacio (opcional)", value: all.first { $0.code == form.spaceCode }?.name,
                options: all.sorted { $0.name < $1.name }.map { ($0.code, $0.name) }, failed: false, disabled: locked,
                clearTitle: "Sin espacio", retry: {}
            ) { form.spaceCode = $0 }
        }
    }

    private func loadSpaces() async {
        guard let building = form.buildingCode, let floor = form.floorCode else { spaces = .none; return }
        spaces = .loading
        let read = await lost.spaces(building: building, floor: floor)
        // The person picked another floor while it was read: that answer is not theirs any more.
        guard !Task.isCancelled, form.buildingCode == building, form.floorCode == floor else { return }
        spaces = read.map { .loaded($0) } ?? .failed
    }

    private var codeField: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Código", text: $form.code)
                .font(.system(.title3, design: .monospaced, weight: .semibold))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .privacySensitive()
                .padding(.horizontal, 12)
                .frame(minHeight: KMetrics.fieldHeight)
                .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous).stroke(KColor.border))
                .disabled(locked)
            Text("Pídeselo a Recepción cuando entregues el objeto. Sirve una sola vez y dura 15 minutos.")
                .font(KType.meta).foregroundStyle(KColor.textSoft)
        }
    }

    // MARK: Status and actions

    @ViewBuilder
    private var status: some View {
        if model.state == .waiting {
            VStack(alignment: .leading, spacing: 4) {
                // Announced once with the wait as it first arrived; the seconds below change silently.
                InlineMessage(kind: .error, text: HandInText.waiting(model.announcedWait ?? model.waitSeconds))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(HandInText.waiting(model.announcedWait ?? model.waitSeconds))
                Text("Quedan \(String(format: "%d:%02d", model.waitSeconds / 60, model.waitSeconds % 60))")
                    .font(KType.rowTitle).monospacedDigit().foregroundStyle(KColor.textSoft).accessibilityHidden(true)
            }
        } else if let note = HandInText.note(for: model.state) {
            HStack(alignment: .top, spacing: 10) {
                if model.state == .checking { ProgressView() }
                InlineMessage(kind: note.kind, text: note.text)
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch model.state {
        case .unsure:
            VStack(spacing: 10) {
                PrimaryButton(title: "Revisar de nuevo", height: buttonHeight) { Task { await model.recheck() } }
                Button("Ver entregados") { onClose(true) }.font(KType.link).tint(KColor.action).frame(minHeight: 44)
            }
        default:
            PrimaryButton(title: buttonTitle, isLoading: working, height: buttonHeight) { Task { await model.send(form) } }
                .disabled(working || model.state == .waiting)
        }
    }

    private var buttonTitle: String {
        switch model.state {
        case .sending: "Enviando…"
        case .checking: "Revisando…"
        case .notSent: "Enviar otra vez"
        default: "Entregar objeto"
        }
    }

    private var sent: some View {
        VStack(spacing: 12) {
            NoticeCard(systemImage: "checkmark", tint: KColor.passed, title: "Entrega registrada", message: "Gracias. El objeto queda guardado en Recepción y lo ves en Entregados con su estado. Si su dueño lo reclama, Recepción se lo entrega.")
            PrimaryButton(title: "Ver entregados", height: buttonHeight) { onClose(true) }
            Button("Cerrar") { onClose(false) }.font(KType.link).tint(KColor.action).frame(minHeight: 44)
        }
    }
}

/// A choice from a list read from the API or the map: a menu with the value, or the question it answers. With
/// `clearTitle`, a first entry takes the choice back.
struct PickerField: View {
    let placeholder: String
    let value: String?
    let options: [(code: String, name: String)]
    let failed: Bool
    let disabled: Bool
    var clearTitle: String?
    let retry: () -> Void
    let choose: (String?) -> Void

    init(placeholder: String, value: String?, options: [(code: String, name: String)], failed: Bool, disabled: Bool, clearTitle: String? = nil, retry: @escaping () -> Void, choose: @escaping (String?) -> Void) {
        self.placeholder = placeholder
        self.value = value
        self.options = options
        self.failed = failed
        self.disabled = disabled
        self.clearTitle = clearTitle
        self.retry = retry
        self.choose = choose
    }

    var body: some View {
        if failed {
            HStack {
                Text("No pudimos leer las opciones.").font(KType.meta).foregroundStyle(KColor.textSoft)
                Button("Reintentar", action: retry).font(KType.meta).tint(KColor.action).frame(minHeight: 44)
            }
        } else {
            Menu {
                if let clearTitle { Button(clearTitle) { choose(nil) } }
                ForEach(options, id: \.code) { option in Button(option.name) { choose(option.code) } }
            } label: {
                HStack(spacing: 6) {
                    Text(value ?? placeholder).font(KType.rowTitle).foregroundStyle(value == nil ? KColor.textSoft : KColor.text).lineLimit(2)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(KType.label).foregroundStyle(KColor.textSoft)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: KMetrics.fieldHeight, alignment: .leading)
                .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous).stroke(KColor.border))
            }
            .disabled(disabled || options.isEmpty)
            .accessibilityLabel("\(placeholder): \(value ?? "sin elegir")")
        }
    }
}
