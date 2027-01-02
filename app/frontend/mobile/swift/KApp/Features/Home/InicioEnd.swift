import SwiftUI

/// Where Inicio comes to rest when read to its end. "Ver la ruta" is a solid block of colour: any of it under the
/// fading edge of the bar at the top shows below the pill and reads as a fault. The page is then made long enough for the
/// button to end well inside the solid ground.
enum InicioEnd {
    static let space = "kapp.inicio.page"

    /// How far inside the solid ground the button ends, for its soft edge.
    static let margin: CGFloat = 18

    /// The room to add at the foot of the page. `button` is where the button stands in the page, `content` the page's own
    /// height, `viewport` what is seen of it at once, and `solid` and `clear` how far down from the top the bar's ground
    /// is solid and where it ends.
    static func room(button: CGRect, content: CGFloat, viewport: CGFloat, solid: CGFloat, clear: CGFloat) -> CGFloat {
        let rest = content - viewport
        let hidden = solid - margin
        guard !button.isEmpty, rest > 0, button.minY - rest < clear, button.maxY - rest > hidden else { return 0 }
        return (button.maxY - rest - hidden).rounded(.up)
    }
}

private struct InicioButtonKey: EnvironmentKey {
    static let defaultValue: (CGRect) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Set by Inicio's page: what must not be left half under the bar reports where it stands.
    var inicioButton: (CGRect) -> Void {
        get { self[InicioButtonKey.self] }
        set { self[InicioButtonKey.self] = newValue }
    }
}

private struct ClearsInicioBar: ViewModifier {
    @Environment(\.inicioButton) private var report

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(InicioEnd.space)) }, action: { report($0) })
            .onDisappear { report(.zero) }
    }
}

extension View {
    func clearsInicioBar() -> some View { modifier(ClearsInicioBar()) }
}
