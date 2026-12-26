import SwiftUI

/// The words of "Mis reclamos". A rejected claim says its state and nothing else: the API sends no reason
/// and the screen does not guess one, not even which detail did not match.
enum MyClaimsText {
    static func stateName(_ state: ClaimState) -> String {
        switch state {
        case .pending: "En revisión"
        case .confirmed: "Confirmado"
        case .rejected: "Rechazado"
        case .cancelled: "Retirado"
        case .completed: "Recogido"
        case .unknown: "Estado sin leer"
        }
    }

    static func note(_ state: ClaimState) -> String? {
        switch state {
        case .pending: "Recepción lo está revisando."
        case .confirmed: "Ve a Recepción con tu carné o cédula y pide tu código cuando estés en el mostrador."
        default: nil
        }
    }

    static func retireBody(_ state: ClaimState) -> String {
        state == .confirmed
            ? "El objeto vuelve a la lista y, si ya tenías un código, deja de servir. El reclamo queda en tu historial como retirado."
            : "El reclamo queda retirado en tu historial."
    }

    static func cancelNote(_ note: MyClaimsModel.CancelNote) -> String {
        switch note {
        case .unknown: "No pudimos confirmar si se retiró. Esto es lo último que pudimos leer."
        case .refused(.conflict): "Este reclamo ya no se podía retirar. Mira cómo quedó."
        case .refused: "No pudimos retirar el reclamo. Puedes intentarlo otra vez."
        }
    }

    static func rowLabel(_ claim: MyClaim) -> String {
        "\(claim.item.categoryName). \(claim.item.place.text). \(stateName(claim.state)). Encontrado el \(LostFoundText.foundOn(claim.item.foundOn))."
    }
}

/// "Mis reclamos": the caller's claims with where each stands. Empty is only a `200` with no claims; a list
/// that could not be read is said so, and what was read before stays with a notice that it may be old.
struct MyClaimsSection: View {
    let model: MyClaimsModel
    @State private var retiring: MyClaim?
    /// The claim whose code is being asked for, with the model that owns that code.
    @State private var delivering: Delivering?

    private struct Delivering: Identifiable {
        let claim: MyClaim
        let model: DeliveryModel
        var id: String { claim.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let note = model.cancelNote {
                InlineMessage(kind: .error, text: MyClaimsText.cancelNote(note)) { model.dismissNote() }
            }
            content
        }
        .task { await model.load() }
        // Read again once, whichever way the sheet closed (the X, a button or the swipe): after collecting the
        // object the card would still say "Confirmado".
        .sheet(item: $delivering, onDismiss: { Task { await model.load() } }) { open in
            DeliverySheet(claim: open.claim, model: open.model) { _ in // already on Mis reclamos: "Ver mis reclamos" only closes
                delivering = nil
            }
        }
        .confirmationDialog(
            retiring.map { "¿Retirar tu reclamo de «\($0.item.categoryName)»?" } ?? "",
            isPresented: Binding(get: { retiring != nil }, set: { if !$0 { retiring = nil } }),
            titleVisibility: .visible,
            presenting: retiring
        ) { claim in
            Button("Retirar reclamo", role: .destructive) { Task { await model.retire(claim.id) } }
            Button("No, dejarlo", role: .cancel) {}
        } message: { claim in
            Text(MyClaimsText.retireBody(claim.state))
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.listing {
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Leyendo tus reclamos…").font(KType.body).foregroundStyle(KColor.textSoft)
            }
            .frame(maxWidth: .infinity, minHeight: 120)
            .accessibilityElement(children: .combine)
        case .failed(let problem):
            failure(problem)
        case .loaded(let claims, let next, let loadingMore, let moreProblem, let stale):
            if claims.isEmpty {
                NoticeCard(systemImage: "tray", title: "No tienes reclamos", message: "Cuando reclames un objeto, lo ves aquí con su estado.")
            } else {
                if stale != nil {
                    InlineMessage(kind: .info, text: "No pudimos actualizar tus reclamos. Lo que ves puede estar desactualizado.")
                }
                ForEach(claims) { claim in
                    ClaimRow(claim: claim, retiring: model.retiring.contains(claim.id), onAtDesk: { delivering = Delivering(claim: claim, model: model.deliveryModel()) }) { retiring = claim }
                }
                if moreProblem != nil {
                    InlineMessage(kind: .error, text: "No pudimos leer más reclamos. Lo que ves sigue ahí.")
                }
                if loadingMore {
                    HStack(spacing: 10) { ProgressView(); Text("Leyendo más reclamos…").font(KType.body).foregroundStyle(KColor.textSoft) }
                        .frame(minHeight: 44)
                } else if next != nil {
                    Button { Task { await model.loadMore() } } label: {
                        Text("Ver más").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func failure(_ problem: LostFoundProblem) -> some View {
        let (icon, title, message): (String, String, String) = {
            switch problem {
            case .offline: ("wifi.slash", "Sin conexión", "No pudimos leer tus reclamos. Revisa tu conexión y vuelve a intentarlo.")
            case .unavailable: ("exclamationmark.triangle", "Objetos perdidos no está disponible", "Por ahora no podemos saber cómo van tus reclamos. Eso no significa que no tengas. Vuelve a intentarlo más tarde.")
            case .busy(let seconds): ("clock", "El servicio está ocupado", "Vuelve a intentarlo en \(LostFoundProblem.wait(seconds)).")
            case .forbidden: ("lock", "Tu cuenta no puede usar objetos perdidos", "Si crees que es un error, escribe a TI.")
            case .signedOut: ("person.crop.circle.badge.exclamationmark", "Tu sesión expiró", "Vuelve a ingresar.")
            default: ("exclamationmark.triangle", "No pudimos leerlos", "Algo falló de nuestro lado. Puedes intentarlo otra vez.")
            }
        }()
        return NoticeCard(systemImage: icon, tint: KColor.error, title: title, message: message, actionTitle: problem == .forbidden ? nil : "Reintentar") {
            Task { await model.load() }
        }
    }
}

/// One claim: the object as the list showed it, the state, what happens next, and "Retirar" while it can be.
private struct ClaimRow: View {
    let claim: MyClaim
    let retiring: Bool
    let onAtDesk: () -> Void
    let onRetire: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(claim.item.categoryName).font(KType.section).foregroundStyle(KColor.text)
                Text(claim.item.place.text).font(KType.body).foregroundStyle(KColor.textSoft)
                Text("Encontrado el \(LostFoundText.foundOn(claim.item.foundOn))").font(KType.meta).foregroundStyle(KColor.textSoft)
                StateChip(state: claim.state).padding(.top, 4)
                if let note = MyClaimsText.note(claim.state) {
                    Text(note).font(KType.body).foregroundStyle(KColor.text).padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([MyClaimsText.rowLabel(claim), MyClaimsText.note(claim.state)].compactMap { $0 }.joined(separator: " "))
            if claim.state == .confirmed {
                PrimaryButton(title: "Estoy en el mostrador", height: typeSize.isAccessibilitySize ? 104 : KMetrics.buttonHeight, action: onAtDesk)
            }
            if claim.state.isOpen {
                Button(action: onRetire) {
                    // A quiet action: what matters on a card is the state and what to do next, not this.
                    Text(retiring ? "Retirando…" : "Retirar reclamo")
                        .font(KType.rowTitle)
                        .foregroundStyle(KColor.error)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(retiring)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(elevated: false)
    }
}

/// The state as a word and a mark, so colour is never the only thing that says it.
private struct StateChip: View {
    let state: ClaimState

    private var mark: (symbol: String, tint: Color) {
        switch state {
        case .pending: ("clock", KColor.brandText)
        case .confirmed: ("checkmark.circle", KColor.passed)
        case .completed: ("shippingbox", KColor.passed)
        case .rejected: ("xmark.circle", KColor.error)
        case .cancelled, .unknown: ("minus.circle", KColor.textSoft)
        }
    }

    var body: some View {
        Label(MyClaimsText.stateName(state), systemImage: mark.symbol)
            .font(KType.rowTitle)
            .foregroundStyle(mark.tint)
    }
}
