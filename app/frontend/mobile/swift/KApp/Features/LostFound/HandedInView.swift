import SwiftUI

enum HandedInText {
    static func stateName(_ state: ItemState) -> String {
        switch state {
        case .inStorage: "En Recepción"
        case .reserved: "Reservado"
        case .delivered: "Entregado a su dueño"
        case .unknown: "Estado sin leer"
        }
    }

    static func rowLabel(_ item: HandedInItem) -> String {
        "\(item.categoryName). \(item.place.text). \(stateName(item.state)). Encontrado el \(LostFoundText.foundOn(item.foundOn))."
    }
}

/// "Entregados": what I handed in and where each stands. Only the category, the place and the day, never what
/// anybody wrote about the object. Empty is only a `200` with nothing; a read that failed says so.
struct HandedInSection: View {
    let model: HandedInModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
        }
        .task { await model.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.listing {
        case .loading:
            HStack(spacing: 10) { ProgressView(); Text("Leyendo lo que entregaste…").font(KType.body).foregroundStyle(KColor.textSoft) }
                .frame(maxWidth: .infinity, minHeight: 120)
                .accessibilityElement(children: .combine)
        case .failed(let problem):
            failure(problem)
        case .loaded(let items, let next, let loadingMore, let moreProblem, let stale):
            if items.isEmpty {
                NoticeCard(systemImage: "tray", title: "Todavía no has entregado objetos", message: "Cuando entregues uno en Recepción, lo ves aquí con su estado.")
            } else {
                if stale != nil { InlineMessage(kind: .info, text: "No pudimos actualizar tus entregas. Lo que ves puede estar desactualizado.") }
                ForEach(items) { HandedInRow(item: $0) }
                if moreProblem != nil { InlineMessage(kind: .error, text: "No pudimos leer más entregas. Lo que ves sigue ahí.") }
                if loadingMore {
                    HStack(spacing: 10) { ProgressView(); Text("Leyendo más entregas…").font(KType.body).foregroundStyle(KColor.textSoft) }.frame(minHeight: 44)
                } else if next != nil {
                    Button { Task { await model.loadMore() } } label: { Text("Ver más").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    private func failure(_ problem: LostFoundProblem) -> some View {
        let (icon, title, message): (String, String, String) = {
            switch problem {
            case .offline: ("wifi.slash", "Sin conexión", "No pudimos leer lo que entregaste. Revisa tu conexión y vuelve a intentarlo.")
            case .unavailable: ("exclamationmark.triangle", "Objetos perdidos no está disponible", "Por ahora no podemos saber qué entregaste. Eso no significa que no hayas entregado nada. Vuelve a intentarlo más tarde.")
            case .busy(let seconds): ("clock", "El servicio está ocupado", "Vuelve a intentarlo en \(LostFoundProblem.wait(seconds)).")
            case .forbidden: ("lock", "Tu cuenta no puede usar objetos perdidos", "Si crees que es un error, escribe a TI.")
            case .signedOut: ("person.crop.circle.badge.exclamationmark", "Tu sesión expiró", "Vuelve a ingresar.")
            default: ("exclamationmark.triangle", "No pudimos leerlo", "Algo falló de nuestro lado. Puedes intentarlo otra vez.")
            }
        }()
        return NoticeCard(systemImage: icon, tint: KColor.error, title: title, message: message, actionTitle: problem == .forbidden ? nil : "Reintentar") {
            Task { await model.load() }
        }
    }
}

private struct HandedInRow: View {
    let item: HandedInItem

    private var mark: (symbol: String, tint: Color) {
        switch item.state {
        case .inStorage: ("shippingbox", KColor.brandText)
        case .reserved: ("clock", KColor.brandText)
        case .delivered: ("checkmark.circle", KColor.passed)
        case .unknown: ("minus.circle", KColor.textSoft)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.categoryName).font(KType.section).foregroundStyle(KColor.text)
            Text(item.place.text).font(KType.body).foregroundStyle(KColor.textSoft)
            Text("Encontrado el \(LostFoundText.foundOn(item.foundOn))").font(KType.meta).foregroundStyle(KColor.textSoft)
            Label(HandedInText.stateName(item.state), systemImage: mark.symbol)
                .font(KType.rowTitle).foregroundStyle(mark.tint).padding(.top, 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(elevated: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HandedInText.rowLabel(item))
    }
}
