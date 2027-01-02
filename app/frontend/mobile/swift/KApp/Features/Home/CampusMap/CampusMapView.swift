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
    /// How far the view fades out under the covered top and above its bottom edge: no name is written there.
    var fades = EdgeInsets()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let frame = geometry.frame(target: focus.target, origin: focus.origin)
        CampusMapCanvas(geometry: geometry, focus: focus, frame: frame, covered: covered, fades: fades)
            // Inicio is drawn again each minute; the picture only when what it shows changes.
            .equatable()
            .overlay { walk(frame) }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: frame)
            .accessibilityElement()
            .accessibilityLabel(Self.spoken(geometry, focus))
            .accessibilityAddTraits(.isImage)
    }

    /// The dotted line from where the person is coming to where they are going, its dots walking there. Straight and over
    /// the roofs: it joins two places and is not mistaken for a way to walk. Drawn apart from the map, which is then not
    /// drawn again on each step of the dots. Still with "reduce motion".
    @ViewBuilder private func walk(_ frame: CampusFrame) -> some View {
        if let origin = geometry.building(focus.origin), let target = geometry.building(focus.target) {
            let line = CampusWalkLine(
                from: CGPoint(x: origin.bounds.midX, y: origin.bounds.midY), to: CGPoint(x: target.bounds.midX, y: target.bounds.midY),
                frame: frame, covered: covered
            )
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion || scenePhase != .active)) { context in
                line.stroke(KColor.action, style: StrokeStyle(
                    lineWidth: 4, lineCap: .round, dash: CampusWalkLine.dash,
                    dashPhase: reduceMotion ? 0 : CampusWalkLine.phase(at: context.date.timeIntervalSinceReferenceDate)
                ))
            }
            .allowsHitTesting(false)
        }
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
    var fades = EdgeInsets()
    /// Mapa's campus: the university's buildings stand out and carry their names. Inicio lights only the one that matters.
    var named = false

    nonisolated static func == (a: CampusMapCanvas, b: CampusMapCanvas) -> Bool {
        MainActor.assumeIsolated { a.frame == b.frame && a.focus == b.focus && a.covered == b.covered && a.fades == b.fades && a.named == b.named && a.geometry == b.geometry }
    }

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(frame.side, AnimatablePair(frame.x, frame.y)) }
        set { frame = CampusFrame(x: newValue.second.first, y: newValue.second.second, side: newValue.first) }
    }

    static let ground = KColor.dynamic(light: 0xE9E1EE, dark: 0x1D1424)
    private static let block = KColor.dynamic(light: 0xDBD0E2, dark: 0x2B1D35)
    private static let building = KColor.dynamic(light: 0xB9A6C6, dark: 0x513A60)
    private static let university = KColor.dynamic(light: 0x6E3F85, dark: 0xA97BC0)

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.ground))
            // Everything is laid out in what is left below the covered top, and drawn past it.
            context.translateBy(x: 0, y: covered)
            let size = CGSize(width: size.width, height: max(size.height - covered, 1))
            context.fill(path(geometry.blocks, size), with: .color(Self.block))
            for shape in geometry.buildings {
                let lit = shape.code == focus.target
                context.fill(path(shape.rings, size), with: .color(lit ? Color(apiHex: focus.color) : named ? Self.university : Self.building))
                // An outline in the text ink: a pale course colour would otherwise melt into the ground.
                if lit { context.stroke(path(shape.rings, size), with: .color(KColor.text.opacity(0.55)), lineWidth: 1) }
            }
            if named {
                names(in: &context, size: size)
            } else if let target = geometry.building(focus.target) {
                let end = frame.place(CGPoint(x: target.bounds.midX, y: target.bounds.midY), in: size)
                let origin = geometry.building(focus.origin)
                if let origin {
                    let start = frame.place(CGPoint(x: origin.bounds.midX, y: origin.bounds.midY), in: size)
                    let dot = Path(ellipseIn: CGRect(x: start.x - 6, y: start.y - 6, width: 12, height: 12))
                    context.fill(dot, with: .color(KColor.action))
                    context.stroke(dot, with: .color(.white), lineWidth: 3)
                }
                label(target, from: origin, in: &context, size: size)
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

    /// The names, on chips so they read over any roof: the target's on the side away from the origin, clear of the
    /// line, and the origin's at the other end, only where it collides with nothing.
    private func label(_ target: CampusMapGeometry.Shape, from origin: CampusMapGeometry.Shape?, in context: inout GraphicsContext, size: CGSize) {
        let bounds = CGRect(x: 2, y: fades.top + 2, width: size.width - 4, height: max(size.height - fades.top - fades.bottom - 4, 1))
        let roof = screen(target, size)
        let end = frame.place(CGPoint(x: target.bounds.midX, y: target.bounds.midY), in: size)
        let start = origin.map { frame.place(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), in: size) }
        let dot = start.map { CGRect(x: $0.x - 8, y: $0.y - 8, width: 16, height: 16) }

        let name = resolve(target.name, in: context, size: size)
        let toOrigin = start.map { CampusMapLabels.side(of: $0, from: end) }
        // Away from the origin first; the side facing it, where the line runs, last.
        let sides: [CampusMapLabels.Side] = toOrigin.map { facing in
            [facing.opposite] + CampusMapLabels.Side.allCases.filter { $0 != facing && $0 != facing.opposite } + [facing]
        } ?? [.below, .above, .right, .left]
        let box = CampusMapLabels.box(name.size, beside: roof, sides: sides, in: bounds, avoiding: dot.map { [$0] } ?? [])
            ?? CampusMapLabels.place(name.size, beside: roof, sides[0], in: bounds)
        draw(name.text, in: box, &context)

        guard let origin, let dot, let toOrigin else { return }
        let from = resolve(origin.name, in: context, size: size)
        let across = CampusMapLabels.Side.allCases.filter { $0 != toOrigin && $0 != toOrigin.opposite }
        if let other = CampusMapLabels.box(
            from.size, beside: screen(origin, size).union(dot), sides: [toOrigin] + across, in: bounds,
            avoiding: [roof, CampusMapLabels.chip(box)]
        ) {
            draw(from.text, in: other, &context)
        }
    }

    /// Every building's name, placed all at once (`CampusMapLabels.layout`), the chosen one's first and then the
    /// biggest roofs': should the view be too small for them all, the last ones are the ones left to the chips above.
    private func names(in context: inout GraphicsContext, size: CGSize) {
        let bounds = CGRect(x: 2, y: fades.top + 2, width: size.width - 4, height: max(size.height - fades.top - fades.bottom - 4, 1))
        let roofs = geometry.buildings.map { (shape: $0, roof: screen($0, size)) }
            .filter { bounds.intersects($0.roof) }
            .sorted {
                let first = $0.shape.code == focus.target, second = $1.shape.code == focus.target
                return first != second ? first : $0.roof.width * $0.roof.height > $1.roof.width * $1.roof.height
            }
        let texts = roofs.map { resolve($0.shape.name, in: context, size: CGSize(width: size.width * 0.55, height: size.height)) }
        let places = CampusMapLabels.layout(zip(roofs, texts).map { CampusMapLabels.Named(roof: $0.roof, text: $1.size) }, in: bounds)
        // Every line under every name.
        for leader in places.compactMap({ $0?.line }) {
            var line = Path()
            line.move(to: leader.start)
            line.addLine(to: leader.end)
            context.stroke(line, with: .color(KColor.text.opacity(0.4)), lineWidth: 1)
        }
        for (text, place) in zip(texts, places) {
            if let place { draw(text.text, in: place.box, &context) }
        }
    }

    /// The box around a building as the view shows it.
    private func screen(_ shape: CampusMapGeometry.Shape, _ size: CGSize) -> CGRect {
        CampusMapGeometry.box(shape.rings.flatMap { $0 }.map { frame.place($0, in: size) })
    }

    private func resolve(_ name: String, in context: GraphicsContext, size: CGSize) -> (text: GraphicsContext.ResolvedText, size: CGSize) {
        let text = context.resolve(Text(name).font(KFont.fixed(11, weight: .semibold)).foregroundStyle(KColor.text))
        return (text, text.measure(in: CGSize(width: size.width * 0.7, height: 60)))
    }

    private func draw(_ text: GraphicsContext.ResolvedText, in box: CGRect, _ context: inout GraphicsContext) {
        context.fill(Path(roundedRect: CampusMapLabels.chip(box), cornerRadius: 8), with: .color(Self.ground))
        context.draw(text, in: box)
    }
}

/// The line of the walk, placed as the map places its buildings, and gliding with it.
struct CampusWalkLine: Shape {
    let from: CGPoint
    let to: CGPoint
    var frame: CampusFrame
    let covered: CGFloat

    static let dash: [CGFloat] = [0.1, 9]
    /// Points a second the dots go.
    private static let speed = 16.0

    /// Negative and falling: the pattern then moves from the start of the line towards its end.
    static func phase(at time: TimeInterval) -> CGFloat {
        let period = Double(dash.reduce(0, +))
        return -CGFloat((time * speed).truncatingRemainder(dividingBy: period))
    }

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(frame.side, AnimatablePair(frame.x, frame.y)) }
        set { frame = CampusFrame(x: newValue.second.first, y: newValue.second.second, side: newValue.first) }
    }

    func path(in rect: CGRect) -> Path {
        let size = CGSize(width: rect.width, height: max(rect.height - covered, 1))
        var path = Path()
        for (index, point) in [from, to].enumerated() {
            let placed = frame.place(point, in: size)
            let shifted = CGPoint(x: placed.x, y: placed.y + covered)
            if index == 0 { path.move(to: shifted) } else { path.addLine(to: shifted) }
        }
        return path
    }
}
