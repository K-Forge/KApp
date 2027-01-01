import SwiftUI

/// What a view does when what it shows changes: it comes up a few points and settles. Still with "reduce motion".
private struct SettleIn<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: CGFloat.zero, trigger: value) { view, y in
                view.offset(y: y)
            } keyframes: { _ in
                MoveKeyframe(16)
                SpringKeyframe(0, duration: 0.35, spring: .snappy)
            }
        }
    }
}

extension View {
    func settlesIn<Value: Equatable>(on value: Value) -> some View { modifier(SettleIn(value: value)) }
}
