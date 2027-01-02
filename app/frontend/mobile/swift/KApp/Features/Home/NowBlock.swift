import SwiftUI

/// What Inicio's body opens with (#496): what is happening now, on one card, with the way there. The words are the K's
/// (`NowText`), drawn at the same instant, so the two never disagree.
struct NowBlock: View {
    let text: NowText
    var hasRoute = false
    var onOpenClass: (ClassOccurrence) -> Void = { _ in }
    /// Nil for a role with no map.
    var onDirections: ((ClassOccurrence) -> Void)?
    @ScaledMetric(relativeTo: .title) private var headlineSize: CGFloat = 30

    /// What the way there is called: the route, when it starts at another building.
    static func directionsTitle(hasRoute: Bool) -> String { hasRoute ? "Ver la ruta" : BarContext.directionsLabel }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text.headline)
                .font(KFont.fixed(headlineSize, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(KColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            if let target = text.target {
                Button { onOpenClass(target) } label: { details.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Abre el detalle de la clase")
                // Only when it is time to go: in class there is nowhere to walk to yet.
                if text.goes, let onDirections {
                    PrimaryButton(title: Self.directionsTitle(hasRoute: hasRoute), systemImage: "location.fill", height: 48, radius: 24) { onDirections(target) }
                        .clearsInicioBar()
                        .padding(.top, 14)
                }
            } else {
                details
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(elevated: true)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let subject = text.subject {
                Text(subject).font(KFont.text(.title3, weight: .semibold)).foregroundStyle(KColor.text)
            }
            if !text.facts.isEmpty {
                NowFacts(facts: text.facts)
            } else if let place = text.place {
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

/// One short thing about the class that is coming, with its drawing.
struct NowFact: Hashable {
    let icon: String
    let text: String
}

extension NowText {
    /// When, where and how far, each on its own. Only for a class that is coming; the room and its building apart.
    var facts: [NowFact] {
        guard let time else { return [] }
        let places = (place ?? "").components(separatedBy: " · ").filter { !$0.isEmpty }
        return [NowFact(icon: "clock", text: time)]
            + places.enumerated().map { NowFact(icon: $0.offset == 0 ? "door.left.hand.open" : "building.2", text: $0.element) }
            + (walk.map { [NowFact(icon: "figure.walk", text: $0)] } ?? [])
    }
}

/// The facts side by side, two by two when they do not fit in a row, and one under another with very large text.
struct NowFacts: View {
    let facts: [NowFact]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { ForEach(facts, id: \.self, content: chip) }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                ForEach(Array(stride(from: 0, to: facts.count, by: 2)), id: \.self) { start in
                    GridRow { ForEach(facts[start..<min(start + 2, facts.count)], id: \.self, content: chip) }
                }
            }
            VStack(alignment: .leading, spacing: 6) { ForEach(facts, id: \.self, content: chip) }
        }
    }

    private func chip(_ fact: NowFact) -> some View {
        HStack(spacing: 5) {
            Image(systemName: fact.icon).foregroundStyle(KColor.subject).accessibilityHidden(true)
            Text(fact.text).foregroundStyle(KColor.textSoft)
        }
        .font(KFont.text(.callout, weight: .semibold))
    }
}
