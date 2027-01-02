import SwiftUI

/// The floors of a building as an elevator's buttons: one thin column, the highest on top. A swipe to the left, or
/// its chevron, puts it away.
struct FloorRail: View {
    /// The lowest first.
    let floors: [BuildingFloor]
    let selected: String?
    let tint: Color
    let onChoose: (String) -> Void
    let onHide: () -> Void

    static let width: CGFloat = 52
    /// Left clear at the screen's edge for the tab that opens the notices, which sits halfway down it.
    static let edgeClearance: CGFloat = 24

    var body: some View {
        VStack(spacing: 6) {
            Button(action: onHide) {
                Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).foregroundStyle(KColor.textSoft)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Ocultar los pisos")
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 6) {
                    ForEach(floors.reversed()) { floor in
                        let on = floor.code == selected
                        Button { onChoose(floor.code) } label: {
                            Text(floor.code)
                                .font(KFont.fixed(floor.code.count > 2 ? 11 : 15, weight: .semibold))
                                .foregroundStyle(on ? Color.white : KColor.text)
                                .frame(width: 44, height: 44)
                                .background(on ? tint : KColor.surface, in: Circle())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel(floor.name)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(width: Self.width)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 16).onEnded { if $0.translation.width < -24 { onHide() } })
        .sensoryFeedback(.selection, trigger: selected)
    }
}
