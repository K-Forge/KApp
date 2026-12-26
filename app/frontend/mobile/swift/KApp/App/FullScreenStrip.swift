import SwiftUI

/// A strip a build may put above every full-screen presentation. A full-screen cover does not inherit the
/// root's `safeAreaInset`, so a build that keeps a strip on every screen (the demo's, #424) says here what it
/// is and each cover puts it back. The normal app sets nothing, so the strip is empty and nothing changes.
private struct FullScreenStripKey: EnvironmentKey {
    static let defaultValue: AnyView? = nil
}

extension EnvironmentValues {
    var fullScreenStrip: AnyView? {
        get { self[FullScreenStripKey.self] }
        set { self[FullScreenStripKey.self] = newValue }
    }
}

private struct WithFullScreenStrip: ViewModifier {
    @Environment(\.fullScreenStrip) private var strip

    func body(content: Content) -> some View {
        if let strip {
            // Above the screen, not over it: no control or clock is covered.
            content.safeAreaInset(edge: .top, spacing: 0) { strip }
        } else {
            content
        }
    }
}

extension View {
    /// The content of a `fullScreenCover`, with the build's strip above it when there is one.
    func inFullScreenCover() -> some View { modifier(WithFullScreenStrip()) }
}
