import SwiftUI

/// The words of the visitor pass form. "Tú", and a lost answer is told as what it is: nobody knows whether the code was used.
enum VisitorPassText {
    static func problem(_ field: VisitorPassForm.Problem) -> String {
        switch field {
        case .codeEmpty: "Escribe el código que te dio Recepción."
        case .codeConfusable: "Los códigos no tienen 0, O, 1 ni I. Revisa si es otra letra o número."
        case .codeFormat: "El código tiene dos grupos de cuatro, como KL-V-7K2M-QX9P."
        case .documentTypeMissing: "Elige qué documento tienes."
        case .numberEmpty: "Escribe el número de tu documento."
        case .numberCharacters: "Solo letras y números, sin puntos, guiones ni espacios."
        case .numberTooShort: "El número tiene al menos 4 letras o números."
        case .numberTooLong: "El número tiene como máximo 20 letras o números."
        case .nameEmpty: "Escribe tu nombre."
        case .nameTooLong: "El nombre tiene como máximo 120 caracteres."
        }
    }

    static func notice(_ notice: VisitorPassModel.Notice) -> (kind: InlineMessage.Kind, text: String) {
        switch notice {
        case .firstTryMayHaveUsedIt:
            (.error, "Ese código ya está usado. Tu primer intento, cuya respuesta no llegó, pudo haberlo usado. Pide otro código en Recepción.")
        case .problem(let problem):
            switch problem {
            case .notFound: (.error, "Ese código no existe. Revísalo con Recepción.")
            case .alreadyRedeemed: (.error, "Ese código ya se usó. Pide otro en Recepción.")
            case .expired: (.error, "Ese código venció: sirve 12 horas desde que Recepción lo da. Pide otro.")
            case .throttled(let seconds?): (.error, "Has probado muchas veces. Inténtalo de nuevo en \(DamageReportProblem.wait(seconds)).")
            case .throttled(nil): (.error, "Has probado muchas veces. Inténtalo de nuevo en un momento.")
            case .invalid(let message): (.error, message ?? "No aceptamos esos datos. Revísalos e inténtalo otra vez.")
            case .rejected: (.error, "No pudimos canjear el código. Revísalo e inténtalo otra vez.")
            case .outcomeUnknown(let offline):
                (.info, (offline ? "No pudimos conectar con el servidor." : "El servidor tuvo un problema.")
                    + " No sabemos si el código quedó usado: sirve una sola vez y no podemos consultarlo. Puedes intentarlo otra vez; si dice que ya se usó, pide otro código en Recepción.")
            }
        }
    }

    static let purpose = "Recepción guarda tu documento y tu nombre para saber quién estuvo en el edificio. Se borran solos a los 30 días. El pase vale 24 horas y solo abre el Mapa."
}

/// "Entrar con un código" (#456): the visitor pass form, from the login.
///
/// It does not close while a send is under way: the answer would arrive at a form that no longer exists, and a pass already
/// spent would be lost. The document and the name leave memory when it closes.
struct VisitorPassView: View {
    let model: VisitorPassModel
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focus: VisitorPassForm.Field?

    private var documentName: String? { model.form.documentType?.title }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                field("Código de Recepción", .code) {
                    TextField("KL-V-XXXX-XXXX", text: Binding(
                        get: { model.form.code },
                        set: { value in model.edit { $0.code = VisitorPassForm.codeFromInput(value) } }
                    ))
                    .focused($focus, equals: .code)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().keyboardType(.asciiCapable)
                    .modifier(FieldBox())
                }
                field("Tu documento", .documentType) {
                    PickerField(
                        placeholder: "Elige el tipo de documento", value: documentName,
                        options: VisitorPassForm.DocumentType.allCases.map { ($0.rawValue, $0.title) },
                        failed: false, disabled: model.sending, retry: {}
                    ) { code in
                        model.edit { $0.documentType = code.flatMap(VisitorPassForm.DocumentType.init(rawValue:)) }
                        model.leave(.documentType)
                    }
                }
                field("Número del documento", .documentNumber) {
                    TextField("Solo letras y números", text: Binding(get: { model.form.documentNumber }, set: { value in model.edit { $0.documentNumber = value } }))
                        .focused($focus, equals: .documentNumber)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled().keyboardType(.asciiCapable)
                        .modifier(FieldBox())
                }
                field("Tu nombre", .visitorName) {
                    TextField("Nombre y apellido", text: Binding(get: { model.form.visitorName }, set: { value in model.edit { $0.visitorName = value } }))
                        .focused($focus, equals: .visitorName)
                        .textInputAutocapitalization(.words).autocorrectionDisabled()
                        .modifier(FieldBox())
                }
                if let notice = model.notice {
                    let shown = VisitorPassText.notice(notice)
                    InlineMessage(kind: shown.kind, text: shown.text)
                }
                Text(VisitorPassText.purpose).font(KType.meta).foregroundStyle(KColor.textSoft).fixedSize(horizontal: false, vertical: true)
                PrimaryButton(title: model.sending ? "Entrando…" : "Entrar", isLoading: model.sending, height: typeSize.isAccessibilitySize ? 76 : KMetrics.fieldHeight) {
                    focus = nil
                    Task { await model.submit() }
                }
                .disabled(model.sending)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(KColor.surface)
        .interactiveDismissDisabled(model.sending)
        .onChange(of: focus) { old, _ in if let old { model.leave(old) } }
        .onDisappear { model.wipe() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Entrar como visitante").font(KType.subject).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
                Text("Escribe el código que te dio Recepción y tus datos.").font(KType.body).foregroundStyle(KColor.textSoft)
            }
            Spacer(minLength: 8)
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(KColor.textSoft).frame(width: 44, height: 44)
            }
            .disabled(model.sending)
            .accessibilityLabel("Cerrar")
        }
    }

    private func field<Content: View>(_ title: String, _ field: VisitorPassForm.Field, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(KType.fieldLabel).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
            content()
            if let problem = model.shownProblem(field) {
                Text(VisitorPassText.problem(problem)).font(KType.meta).foregroundStyle(KColor.error).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct FieldBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(KType.body).padding(.horizontal, 12).frame(minHeight: KMetrics.fieldHeight)
            .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous).stroke(KColor.border))
    }
}
