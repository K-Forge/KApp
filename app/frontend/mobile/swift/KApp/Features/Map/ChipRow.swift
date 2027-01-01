import SwiftUI

/// A row of choices that slides sideways, the chosen one filled: Mapa's buildings and floors, one touch away instead of
/// inside a menu.
struct ChipRow: View {
    struct Chip: Identifiable, Equatable {
        let id: String
        let title: String
        /// What VoiceOver says, when it is more than the title.
        var spoken: String?
    }

    /// What is being chosen, for VoiceOver.
    let title: String
    let chips: [Chip]
    let selected: String?
    let onSelect: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(chips) { chip($0) }
                }
                .padding(.horizontal, KMetrics.screenPadding)
            }
            .onAppear { scroller.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { _, code in
                withAnimation(reduceMotion ? nil : .snappy) { scroller.scrollTo(code, anchor: .center) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func chip(_ chip: Chip) -> some View {
        let chosen = chip.id == selected
        return Button { onSelect(chip.id) } label: {
            Text(chip.title)
                .font(KFont.text(.callout, weight: .semibold))
                .foregroundStyle(chosen ? KColor.onAction : KColor.text)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(chosen ? KColor.actionFill : KColor.surface, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .id(chip.id)
        .accessibilityLabel(chip.spoken ?? chip.title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: chosen)
    }
}
