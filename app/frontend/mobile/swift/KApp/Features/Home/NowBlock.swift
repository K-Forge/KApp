import SwiftUI

/// What Inicio's body opens with (#496): what is happening now, said large, with the way there. The words are the K's
/// (`NowText`), drawn at the same instant, so the two never disagree. Mirrors the `.now` block of `Inicio-en-vivo.html`.
struct NowBlock: View {
    let text: NowText
    var hasRoute = false
    var onOpenClass: (ClassOccurrence) -> Void = { _ in }
    /// Nil for a role with no map.
    var onDirections: ((ClassOccurrence) -> Void)?
    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize: CGFloat = 42

    /// What the way there is called: the route, when it starts at another building.
    static func directionsTitle(hasRoute: Bool) -> String { hasRoute ? "Ver la ruta" : BarContext.directionsLabel }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text.headline)
                .font(KFont.fixed(headlineSize, weight: .bold))
                .tracking(-1)
                .foregroundStyle(KColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 8)
            if let target = text.target {
                Button { onOpenClass(target) } label: { details.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Abre el detalle de la clase")
                // Only when it is time to go: in class there is nowhere to walk to yet.
                if text.goes, let onDirections {
                    PrimaryButton(title: Self.directionsTitle(hasRoute: hasRoute), systemImage: "location.fill", height: 54, radius: 27) { onDirections(target) }
                        .clearsInicioBar()
                        .padding(.top, 16)
                }
            } else {
                details
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let subject = text.subject {
                Text(subject).font(KFont.text(.title2, weight: .semibold)).foregroundStyle(KColor.text)
            }
            if let place = text.place {
                Text(place).font(KFont.text(.callout)).foregroundStyle(KColor.textSoft)
            }
            // What follows is said in the K's sheet and in "Tu día"; here only when an event is on.
            if text.hasEvent, let after = text.after {
                Text(after).font(KFont.text(.callout)).foregroundStyle(KColor.textSoft)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
