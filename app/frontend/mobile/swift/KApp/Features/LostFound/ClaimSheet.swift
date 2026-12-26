import SwiftUI

/// The words of the claim form, by where it stands. Spanish, «tú»; one message per state, and no refusal
/// says more than the contract does: a single `409` covers every reason.
enum ClaimText {
    static func message(for state: ClaimFormState, length: Int) -> (kind: InlineMessage.Kind, text: String)? {
        switch state {
        case .editing(let tooShort, let tooLong, let problem):
            if tooShort { return (.error, "Cuéntanos un poco más: escribe al menos \(ClaimModel.minLength) caracteres (llevas \(length)).") }
            if tooLong { return (.error, "Son demasiados caracteres: el máximo es \(ClaimModel.maxLength).") }
            guard let problem else { return nil }
            return (.error, refusal(problem))
        case .checking: return (.info, "Estamos revisando si tu reclamo llegó…")
        case .notSent: return (.error, "No vemos tu reclamo en la lista. Lo que escribiste sigue aquí: puedes enviarlo otra vez.")
        case .unsure: return (.info, "No pudimos saber si tu reclamo llegó. Mira Mis reclamos antes de enviarlo otra vez.")
        case .alreadyClaimed: return (.info, "Ya tienes un reclamo sobre este objeto. Míralo en Mis reclamos.")
        case .sending, .sent: return nil
        }
    }

    static func refusal(_ problem: LostFoundProblem) -> String {
        switch problem {
        // Only before anything was sent: a lost answer after a send is "checking", never these.
        case .offline: "Sin conexión. Tu reclamo no se envió; lo que escribiste sigue aquí."
        case .unavailable: "Objetos perdidos no está disponible por ahora. Tu reclamo no se envió."
        case .busy(let seconds): "El servicio está ocupado. Vuelve a intentarlo en \(LostFoundProblem.wait(seconds))."
        case .forbidden: "Tu cuenta no puede reclamar objetos. Si crees que es un error, escribe a TI."
        case .signedOut: "Tu sesión terminó. Vuelve a entrar para reclamar."
        case .notFound: "Este objeto ya no está en la lista."
        // One refusal for every reason: it does not say which one, and neither do we.
        case .conflict: "No pudimos enviar este reclamo. Puede que el objeto ya no esté disponible o que ya hayas enviado los reclamos que se permiten. Mira Mis reclamos para ver los tuyos."
        case .invalid: "No pudimos enviar tu reclamo: revisa lo que escribiste."
        default: "No pudimos enviar tu reclamo. Puedes intentarlo otra vez."
        }
    }
}

/// Claiming one object. What the person typed stays through every refusal; closing it with text asks first.
/// The object is only what the list showed: the form says nothing about it that the list did not.
struct ClaimSheet: View {
    let item: PublicItem
    let model: ClaimModel
    /// Closes the sheet; `seeMine` is true when the person asked to see their claims.
    let onClose: (_ seeMine: Bool) -> Void

    @State private var text: String
    @State private var asking = false
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A button's label must fit at accessibility sizes: the fixed 44 pt would cut it.
    private var buttonHeight: CGFloat { typeSize.isAccessibilitySize ? 76 : KMetrics.buttonHeight }

    init(item: PublicItem, model: ClaimModel, initialText: String = "", onClose: @escaping (_ seeMine: Bool) -> Void) {
        self.item = item
        self.model = model
        self.onClose = onClose
        _text = State(initialValue: initialText)
    }

    private var length: Int { ClaimModel.length(text) }
    private var working: Bool { model.state == .sending || model.state == .checking }
    private var finished: Bool { model.state == .sent }
    /// Already sent or not known: "discard" would promise something nobody can say, so closing does not ask.
    private var settled: Bool { model.state == .unsure || model.state == .alreadyClaimed }
    private var canSend: Bool {
        switch model.state {
        case .editing, .notSent: true
        default: false
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if finished { sent } else { form }
            }
            .padding(KMetrics.screenPadding)
        }
        .background(KColor.background)
        .interactiveDismissDisabled(working || (!text.isEmpty && !finished && !settled))
        .confirmationDialog("¿Descartar lo que escribiste?", isPresented: $asking, titleVisibility: .visible) {
            Button("Descartar", role: .destructive) { onClose(false) }
            Button("Seguir escribiendo", role: .cancel) {}
        } message: {
            Text("Tu descripción no se guarda si cierras.")
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            Text("Reclamar un objeto").font(KType.subject).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button {
                if !text.isEmpty && !finished && !settled { asking = true } else { onClose(false) }
            } label: {
                Image(systemName: "xmark")
                    .font(KType.rowTitle)
                    .foregroundStyle(KColor.text)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            // A send under way cannot be stopped by closing: the claim would arrive anyway, so closing waits for the answer.
            .disabled(working)
            .accessibilityLabel("Cerrar")
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.categoryName).font(KType.section).foregroundStyle(KColor.text)
                Text(item.place.text).font(KType.body).foregroundStyle(KColor.textSoft)
                Text("Encontrado el \(LostFoundText.foundOn(item.foundOn))").font(KType.meta).foregroundStyle(KColor.textSoft)
            }
            .accessibilityElement(children: .combine)
            Text("No mostramos más datos del objeto a propósito. Descríbelo como lo recuerdas: color, marca, señas y qué tiene. Recepción lo compara.")
                .font(KType.body).foregroundStyle(KColor.textSoft)
            VStack(alignment: .leading, spacing: 6) {
                Text("Descríbelo con tus palabras").font(KType.fieldLabel).foregroundStyle(KColor.text)
                TextEditor(text: $text)
                    .font(KType.body)
                    .focused($focused)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: typeSize.isAccessibilitySize ? 240 : 140)
                    .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous).stroke(KColor.border))
                    .disabled(working || model.state == .unsure || model.state == .alreadyClaimed)
                    .onChange(of: text) { _, _ in
                        if canSend { model.edit() }
                    }
                    .accessibilityLabel("Descríbelo con tus palabras")
                Text("\(length) de \(ClaimModel.maxLength)")
                    .font(KType.label)
                    .foregroundStyle(length > ClaimModel.maxLength ? KColor.error : KColor.textSoft)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if let note = ClaimText.message(for: model.state, length: length) {
                HStack(alignment: .top, spacing: 10) {
                    if model.state == .checking { ProgressView() }
                    InlineMessage(kind: note.kind, text: note.text)
                }
                .accessibilityElement(children: .combine)
            }
            actions
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch model.state {
        case .unsure, .alreadyClaimed:
            PrimaryButton(title: "Ver mis reclamos", height: buttonHeight) { onClose(true) }
        default:
            PrimaryButton(title: buttonTitle, isLoading: working, height: buttonHeight) {
                focused = false
                Task { await model.send(text) }
            }
            .disabled(working)
        }
    }

    private var buttonTitle: String {
        switch model.state {
        case .sending: "Enviando…"
        case .checking: "Revisando…"
        case .notSent: "Enviar otra vez"
        default: "Enviar reclamo"
        }
    }

    private var sent: some View {
        VStack(spacing: 12) {
            NoticeCard(systemImage: "checkmark", tint: KColor.passed, title: "Reclamo enviado", message: "Recepción lo va a revisar. Puedes ver cómo va en Mis reclamos.")
            PrimaryButton(title: "Ver mis reclamos", height: buttonHeight) { onClose(true) }
            Button("Cerrar") { onClose(false) }
                .font(KType.link).tint(KColor.action).frame(minHeight: 44)
        }
    }
}
