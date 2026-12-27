import SwiftUI

/// What Inicio's body opens with (#496): what is happening now, said large, with the way there. The words are the K's
/// (`NowText`), drawn at the same instant, so the two never disagree. Mirrors the `.now` block of `Inicio-en-vivo.html`.
struct NowBlock: View {
    let text: NowText
    /// "Sal antes de las…", when there is a walk to plan and the headline does not already say it.
    var leave: String?
    var onOpenClass: (ClassOccurrence) -> Void = { _ in }
    var onDirections: (ClassOccurrence) -> Void = { _ in }
    var offersDirections = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text.headline)
                .font(.system(.largeTitle, weight: .bold))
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
                if offersDirections {
                    PrimaryButton(title: BarContext.directionsLabel, systemImage: "location.fill", height: 52) { onDirections(target) }
                        .padding(.top, 14)
                }
            } else {
                details
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The band is made for a card to ride up over it; text on the purple could not be read.
        .padding(.top, KMetrics.cardOverlap + 14)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let subject = text.subject {
                Text(subject).font(KType.subject).foregroundStyle(KColor.text)
            }
            // With the leave line the walk is already said below.
            if let place = leave == nil ? text.place : text.placeWithoutWalk ?? text.place {
                Text(place).font(KType.body).foregroundStyle(KColor.textSoft)
            }
            if let after = text.after {
                Text(after).font(KType.body).foregroundStyle(KColor.textSoft)
            }
            if let leave {
                Text(leave).font(KType.body).foregroundStyle(KColor.text).padding(.top, 4)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
