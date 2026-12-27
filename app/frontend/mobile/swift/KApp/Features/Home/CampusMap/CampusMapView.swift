import SwiftUI

/// What the map is asked to show: the building of what is happening, in its colour, and where the person comes from.
struct CampusMapFocus: Equatable {
    var target: String?
    var origin: String?
    /// The course's colour, as the API sends it.
    var color: String?
}

/// The campus seen from above (#496 d), as the `.map` of `Inicio-en-vivo.html`. It is a picture: it does not scroll or
/// zoom, and it is drawn again only when what it shows changes.
struct CampusMapView: View {
    let geometry: CampusMapGeometry
    let focus: CampusMapFocus
    /// The top of the view that something else is written over: the framing stays below it.
    var covered: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let frame = geometry.frame(target: focus.target, origin: focus.origin)
        CampusMapCanvas(geometry: geometry, focus: focus, frame: frame, covered: covered)
            // Inicio is drawn again each minute; the picture only when what it shows changes.
            .equatable()
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: frame)
            .accessibilityElement()
            .accessibilityLabel(Self.spoken(geometry, focus))
            .accessibilityAddTraits(.isImage)
    }

    /// What VoiceOver says of the picture. The dotted line joins two buildings, it is not a way through the streets,
    /// so no route is spoken of.
    static func spoken(_ geometry: CampusMapGeometry, _ focus: CampusMapFocus) -> String {
        guard let target = geometry.building(focus.target) else { return "Mapa del campus" }
        guard let origin = geometry.building(focus.origin) else { return "Mapa del campus: \(target.name)" }
        return "Mapa del campus: \(target.name). Vienes de \(origin.name)"
    }
}

/// The drawing. `Animatable` so the frame glides to the next one.
struct CampusMapCanvas: View, Animatable, Equatable {
    let geometry: CampusMapGeometry
    let focus: CampusMapFocus
    var frame: CampusFrame
    var covered: CGFloat = 0

    nonisolated static func == (a: CampusMapCanvas, b: CampusMapCanvas) -> Bool {
        MainActor.assumeIsolated { a.frame == b.frame && a.focus == b.focus && a.covered == b.covered && a.geometry == b.geometry }
    }

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(frame.side, AnimatablePair(frame.x, frame.y)) }
        set { frame = CampusFrame(x: newValue.second.first, y: newValue.second.second, side: newValue.first) }
    }

    static let ground = KColor.dynamic(light: 0xE9E1EE, dark: 0x1D1424)
    private static let block = KColor.dynamic(light: 0xDBD0E2, dark: 0x2B1D35)
    private static let building = KColor.dynamic(light: 0xB9A6C6, dark: 0x513A60)

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.ground))
            // Everything is laid out in what is left below the covered top, and drawn past it.
            context.translateBy(x: 0, y: covered)
            let size = CGSize(width: size.width, height: max(size.height - covered, 1))
            context.fill(path(geometry.blocks, size), with: .color(Self.block))
            for shape in geometry.buildings {
                let lit = shape.code == focus.target
                context.fill(path(shape.rings, size), with: .color(lit ? Color(apiHex: focus.color) : Self.building))
                // An outline in the text ink: a pale course colour would otherwise melt into the ground.
                if lit { context.stroke(path(shape.rings, size), with: .color(KColor.text.opacity(0.55)), lineWidth: 1) }
            }
            if let target = geometry.building(focus.target) {
                let end = frame.place(CGPoint(x: target.bounds.midX, y: target.bounds.midY), in: size)
                if let origin = geometry.building(focus.origin) {
                    let start = frame.place(CGPoint(x: origin.bounds.midX, y: origin.bounds.midY), in: size)
                    // Straight and dotted, over the roofs: it joins two places and is not mistaken for a way to walk.
                    var line = Path()
                    line.move(to: start)
                    line.addLine(to: end)
                    context.stroke(line, with: .color(KColor.action), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [0.1, 9]))
                    let dot = Path(ellipseIn: CGRect(x: start.x - 6, y: start.y - 6, width: 12, height: 12))
                    context.fill(dot, with: .color(KColor.action))
                    context.stroke(dot, with: .color(.white), lineWidth: 3)
                }
                label(target, in: &context, size: size)
            }
        }
    }

    private func path(_ rings: [[CGPoint]], _ size: CGSize) -> Path {
        var path = Path()
        for ring in rings where ring.count > 2 {
            path.addLines(ring.map { frame.place($0, in: size) })
            path.closeSubpath()
        }
        return path
    }

    /// The target's name under it, on a chip so it reads over any roof.
    private func label(_ shape: CampusMapGeometry.Shape, in context: inout GraphicsContext, size: CGSize) {
        let text = context.resolve(Text(shape.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(KColor.text))
        let measured = text.measure(in: CGSize(width: size.width * 0.7, height: 60))
        let below = frame.place(CGPoint(x: shape.bounds.midX, y: shape.bounds.maxY), in: size)
        let x = min(max(below.x - measured.width / 2, 8), size.width - measured.width - 8)
        let box = CGRect(x: x, y: below.y + 8, width: measured.width, height: measured.height)
        context.fill(Path(roundedRect: box.insetBy(dx: -6, dy: -3), cornerRadius: 8), with: .color(Self.ground))
        context.draw(text, in: box)
    }
}
