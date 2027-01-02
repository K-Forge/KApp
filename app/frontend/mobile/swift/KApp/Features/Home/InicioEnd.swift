import SwiftUI

/// Where Inicio comes to rest when read to its end. Anything left cut by the bar at the top, a card, a button's edge,
/// the hours under "Tu día", reads as a fault. The page is then made long enough for it to end inside the solid ground.
/// Each block of the page says where it stands (`clearsInicioBar`), so this holds for whatever ends up there.
enum InicioEnd {
    static let space = "kapp.inicio.page"

    /// How far inside the solid ground a block ends, for its soft edge. Less than the air between two sections, so that
    /// hiding one does not drag the next along.
    static let margin: CGFloat = 8

    /// The room to add at the foot of the page. `blocks` is where each block stands in the page, `content` the page's own
    /// height, `viewport` what is seen of it at once, and `solid` how far down from the top the bar's ground is solid.
    static func room(blocks: [CGRect], content: CGFloat, viewport: CGFloat, solid: CGFloat) -> CGFloat {
        let rest = content - viewport
        guard rest > 0 else { return 0 }
        let hidden = solid - margin
        var room: CGFloat = 0
        // Moving the page up hides one block and may bring the next to the line: until none is cut. Each pass puts at
        // least one block out of sight for good, so it ends.
        while true {
            let end = rest + room
            let cut = blocks.filter { !$0.isEmpty && $0.minY - end < solid && $0.maxY - end > hidden }
            guard let lowest = cut.map(\.maxY).max() else { return room }
            room = (lowest - rest - hidden).rounded(.up)
        }
    }
}

private struct InicioBlockKey: EnvironmentKey {
    static let defaultValue: (UUID, CGRect?) -> Void = { _, _ in }
}

extension EnvironmentValues {
    /// Set by Inicio's page: each block of it reports where it stands, and nil when it goes.
    var inicioBlock: (UUID, CGRect?) -> Void {
        get { self[InicioBlockKey.self] }
        set { self[InicioBlockKey.self] = newValue }
    }
}

private struct ClearsInicioBar: ViewModifier {
    @Environment(\.inicioBlock) private var report
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(InicioEnd.space)) }, action: { report(id, $0) })
            .onDisappear { report(id, nil) }
    }
}

extension View {
    /// Marks a block of Inicio that must not be left cut by the bar.
    func clearsInicioBar() -> some View { modifier(ClearsInicioBar()) }
}
