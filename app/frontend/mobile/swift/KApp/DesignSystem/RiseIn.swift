import SwiftUI

/// The blocks of a page come up one after another when it is first shown, as in the mock-up. With "reduce motion" they
/// are simply there.
private struct RiseIn: ViewModifier {
    let order: Int
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(up || reduceMotion ? 1 : 0)
            .offset(y: up || reduceMotion ? 0 : 24)
            .onAppear {
                withAnimation(.spring(duration: 0.55, bounce: 0.25).delay(Double(order) * 0.06)) { up = true }
            }
    }
}

/// A bar that grows from its start when it is first shown.
private struct GrowIn: ViewModifier {
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: grown || reduceMotion ? 1 : 0, anchor: .leading)
            .onAppear {
                withAnimation(.spring(duration: 0.8, bounce: 0.15).delay(0.15)) { grown = true }
            }
    }
}

extension View {
    func risesIn(_ order: Int = 0) -> some View { modifier(RiseIn(order: order)) }
    func growsIn() -> some View { modifier(GrowIn()) }
}
