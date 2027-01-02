import SwiftUI

/// The words of the report form. One message per refusal; the server's own sentence for a `409`, under a common title.
enum ReportSendText {
    static func issue(_ issue: ReportIssue, length: Int) -> String {
        switch issue {
        case .categoryMissing: "Elige qué se dañó."
        case .descriptionShort: "Cuéntanos un poco más: escribe al menos \(ReportForm.descriptionRange.lowerBound) caracteres (llevas \(length))."
        case .descriptionLong: "Son demasiados caracteres: el máximo es \(ReportForm.descriptionRange.upperBound)."
        case .placeMissing: "Elige el edificio donde está el daño."
        case .server(let message): message ?? "Revisa este dato."
        }
    }

    static func refusal(_ problem: DamageReportProblem) -> String {
        switch problem {
        case .conflict(let message): "No pudimos enviar tu reporte. \(message ?? "Revisa los reportes que ya tienes abiertos.")"
        case .busy(let seconds): "El servicio está ocupado. No se envió nada. Vuelve a intentarlo en \(DamageReportProblem.wait(seconds)); tu texto se conserva."
        case .forbidden: "Tu cuenta no puede reportar daños. Si crees que es un error, escribe a TI."
        case .signedOut: "Tu sesión terminó. Vuelve a entrar para reportar."
        // Only reached when my reports could not be read before sending: nothing was sent.
        default: "No pudimos comprobar tus reportes antes de enviar, así que no se envió nada. Tu texto se conserva; puedes intentarlo otra vez."
        }
    }

    /// Said once, when the wait begins: the 24-hour window is not counted down by the second.
    static func waiting(_ seconds: Int) -> String {
        "Has enviado muchos reportes. El límite son 5 cada 24 horas. Podrás enviar otro en \(DamageReportProblem.wait(seconds)). Tu texto se conserva."
    }

    static func note(for state: ReportSendState) -> (kind: InlineMessage.Kind, text: String)? {
        switch state {
        case .checking: (.info, "Estamos revisando si tu reporte llegó…")
        case .notSent: (.error, "No vemos tu reporte. Lo que escribiste sigue aquí: puedes enviarlo otra vez.")
        case .unsure: (.info, "No pudimos saber si tu reporte llegó, así que no te ofrecemos enviarlo otra vez. Revisa de nuevo en un momento.")
        case .editing(_, let problem?): (.error, refusal(problem))
        default: nil
        }
    }
}

/// Sending a report (#417), after looking. The place starts where the person was looking; the text stays through every refusal.
struct ReportSheet: View {
    let reports: DamageReportsModel
    let model: ReportSendModel
    /// The open reports of the place could not be read: the person is told before sending, and the warning stays in the form.
    let unchecked: Bool
    /// Closes the sheet; `seeMine` is true when the person asked to see their reports.
    let onClose: (_ seeMine: Bool) -> Void

    @State private var form: ReportForm
    @State private var asking = false
    @State private var spaces: DamageReportsModel.Spaces = .none
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var focusedIssue: ReportField?

    init(reports: DamageReportsModel, model: ReportSendModel, unchecked: Bool, form: ReportForm? = nil, onClose: @escaping (_ seeMine: Bool) -> Void) {
        self.reports = reports
        self.model = model
        self.unchecked = unchecked
        self.onClose = onClose
        _form = State(initialValue: form ?? reports.initialForm)
    }

    private var buttonHeight: CGFloat { typeSize.isAccessibilitySize ? 76 : KMetrics.buttonHeight }
    private var working: Bool { model.state == .sending || model.state == .checking }
    private var locked: Bool { working || model.state == .sent || model.state == .unsure }
    private var dirty: Bool { !form.trimmedDescription.isEmpty }
    private var issues: [ReportField: ReportIssue] { if case .editing(let found, _) = model.state { found } else { [:] } }
    /// After a `409` about this category and place, sending the same again would be refused again: it waits for a change.
    private var conflicted: Bool { if case .editing(_, .conflict?) = model.state { true } else { false } }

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
        .task { await reports.loadCategories() }
        .task(id: form.floorCode) { await loadSpaces() }
        .task(id: model.state == .waiting) {
            guard model.state == .waiting else { return }
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(1)); model.tick() }
        }
        .onChange(of: form) { old, new in
            // Typing does not take back a `409`; changing the category or the place does.
            let same = old.categoryCode == new.categoryCode && old.buildingCode == new.buildingCode && old.floorCode == new.floorCode && old.spaceCode == new.spaceCode
            if conflicted && same { return }
            model.edit()
        }
        .onChange(of: model.state) { _, state in
            guard case .editing(let found, _) = state, !found.isEmpty else { return }
            focusedIssue = [ReportField.category, .description, .place].first { found[$0] != nil }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            Text("Reportar un daño").font(KType.subject).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("report-sheet-title")
            Spacer(minLength: 8)
            Button { if dirty && model.state != .sent && model.state != .unsure { asking = true } else { onClose(false) } } label: {
                Image(systemName: "xmark").font(KType.rowTitle).foregroundStyle(KColor.text).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            // Closing does not stop a send under way: the report would arrive anyway, so it waits for the answer.
            .disabled(working)
            .accessibilityLabel("Cerrar")
        }
    }

    // MARK: Fields

    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            if unchecked {
                InlineMessage(kind: .error, text: "No pudimos mirar si ya lo reportaron. Envía este solo si es otro daño.")
            }
            Text("Di qué se dañó y dónde. No escribas nombres de personas: mantenimiento descarta los reportes que las nombran.")
                .font(KType.body).foregroundStyle(KColor.textSoft)
            field("Qué se dañó", .category) {
                PickerField(
                    placeholder: "Elige una categoría", value: reports.categoryOptions.first { $0.code == form.categoryCode }?.name,
                    options: reports.categoryOptions.map { ($0.code, $0.name) }, failed: reports.categories == .failed, disabled: locked,
                    retry: { Task { await reports.loadCategories() } }
                ) { form.categoryCode = $0 }
            }
            field("Dónde está", .place) { placeMenus }
            field("Cuéntalo con tus palabras", .description) { descriptionEditor }
            status
            actions
        }
    }

    private func field<Content: View>(_ title: String, _ field: ReportField, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(KType.fieldLabel).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
            content()
            if let issue = issues[field] {
                Text(ReportSendText.issue(issue, length: field == .description ? form.trimmedDescription.utf16.count : 0))
                    .font(KType.meta).foregroundStyle(KColor.error).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityFocused($focusedIssue, equals: field)
            }
        }
    }

    private var descriptionEditor: some View {
        VStack(alignment: .trailing, spacing: 4) {
            TextEditor(text: $form.description)
                .font(KType.body).scrollContentBackground(.hidden).padding(8)
                .frame(minHeight: typeSize.isAccessibilitySize ? 200 : 110)
                .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous).stroke(KColor.border))
                .disabled(locked)
                .accessibilityLabel("Cuéntalo con tus palabras")
            let length = form.trimmedDescription.utf16.count
            Text("\(length) de \(ReportForm.descriptionRange.upperBound)").font(KType.label)
                .foregroundStyle(length > ReportForm.descriptionRange.upperBound ? KColor.error : KColor.textSoft)
        }
    }

    private var selectedBuilding: Building? { reports.buildingOptions.first { $0.code == form.buildingCode } }

    private var placeMenus: some View {
        VStack(spacing: 8) {
            PickerField(
                placeholder: "Elige el edificio", value: selectedBuilding?.name,
                options: reports.buildingOptions.map { ($0.code, $0.name) }, failed: reports.buildings == .failed, disabled: locked,
                retry: { Task { await reports.retryBuildings() } }
            ) { code in form.buildingCode = code; form.floorCode = nil; form.spaceCode = nil }
            if let building = selectedBuilding, !building.floors.isEmpty {
                PickerField(
                    placeholder: "Piso (opcional)", value: building.floors.first { $0.code == form.floorCode }?.name,
                    options: building.floors.sorted { $0.level < $1.level }.map { ($0.code, $0.name) }, failed: false, disabled: locked,
                    clearTitle: "Sin piso", retry: {}
                ) { form.floorCode = $0; form.spaceCode = nil }
            }
            if form.floorCode != nil { spaceMenu }
        }
    }

    @ViewBuilder
    private var spaceMenu: some View {
        switch spaces {
        case .none, .loading:
            HStack(spacing: 8) { ProgressView(); Text("Leyendo los espacios del piso…").font(KType.meta).foregroundStyle(KColor.textSoft) }.frame(minHeight: 44)
        case .failed:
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
        let read = await reports.spaces(building: building, floor: floor)
        guard !Task.isCancelled, form.buildingCode == building, form.floorCode == floor else { return }
        spaces = read.map { .loaded($0) } ?? .failed
    }

    // MARK: Status and actions

    @ViewBuilder
    private var status: some View {
        if model.state == .waiting {
            // Announced once with the wait as it first arrived; the button below changes silently.
            InlineMessage(kind: .error, text: ReportSendText.waiting(model.announcedWait ?? model.waitSeconds))
        } else if let note = ReportSendText.note(for: model.state) {
            HStack(alignment: .top, spacing: 10) {
                if model.state == .checking { ProgressView() }
                InlineMessage(kind: note.kind, text: note.text)
            }
            .accessibilityElement(children: .combine)
            if conflicted {
                // True whichever the reason (a report of this kind and place, or ten open): the app never reads the server's sentence.
                Text("Si es por la categoría o el lugar, cámbialos y vuelve a enviarlo. También puedes revisar tus reportes abiertos.")
                    .font(KType.meta).foregroundStyle(KColor.textSoft)
                Button("Ver mis reportes") { onClose(true) }.font(KType.link).tint(KColor.action).frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        if model.state == .unsure {
            PrimaryButton(title: "Revisar de nuevo", height: buttonHeight) { Task { await model.recheck() } }
        } else {
            PrimaryButton(title: buttonTitle, isLoading: working, height: buttonHeight) { Task { await model.send(form) } }
                .disabled(working || model.state == .waiting || conflicted)
        }
    }

    private var buttonTitle: String {
        switch model.state {
        case .sending: "Enviando…"
        case .checking: "Revisando…"
        case .notSent: "Enviar otra vez"
        case .waiting: "Enviar reporte · espera \(DamageReportProblem.wait(model.waitSeconds))"
        default: "Enviar reporte"
        }
    }

    private var sent: some View {
        VStack(spacing: 12) {
            NoticeCard(systemImage: "checkmark", tint: KColor.passed, title: "Reporte enviado",
                       message: "Mantenimiento lo revisará. Hasta entonces solo tú y mantenimiento leen tu texto. Mira cómo va en Mis reportes.")
            PrimaryButton(title: "Ver mis reportes", height: buttonHeight) { onClose(true) }
            Button("Cerrar") { onClose(false) }.font(KType.link).tint(KColor.action).frame(minHeight: 44)
        }
    }
}
