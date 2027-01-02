import SwiftUI

/// How the campus is moved under the finger: pure arithmetic, so it is tested without a screen.
struct CampusViewport: Equatable {
    /// What Mapa opens on: the buildings as big as they can be. One or two far from the rest are left out and
    /// pointed at from the edge.
    let home: CampusFrame
    /// All of them: the farthest one can go out.
    let full: CampusFrame
    /// What the centre can reach.
    let limits: CGRect
    private let centres: [String: CGPoint]

    /// The air around the drawing, in points: the zoom buttons' side is the right.
    private static let air = (top: CGFloat(28), left: CGFloat(16), bottom: CGFloat(40), right: CGFloat(16))
    /// Ground around the outer roofs, in metres.
    private static let margin: CGFloat = 16

    init(_ geometry: CampusMapGeometry, size: CGSize = CGSize(width: 402, height: 560)) {
        let boxes = geometry.buildings.map { CampusMapGeometry.box($0.rings.flatMap { $0 }) }
        centres = Dictionary(geometry.buildings.map { ($0.code, CGPoint(x: $0.bounds.midX, y: $0.bounds.midY)) }) { first, _ in first }
        let width = max(size.width - Self.air.left - Self.air.right, 1)
        let height = max(size.height - Self.air.top - Self.air.bottom, 1)
        let shorter = max(min(size.width, size.height), 1)

        func union(_ these: [CGRect]) -> CGRect { these.dropFirst().reduce(these.first ?? .zero) { $0.union($1) } }
        func scale(_ these: [CGRect]) -> CGFloat {
            let box = union(these)
            return min(width / (box.width + Self.margin), height / (box.height + Self.margin))
        }
        func frame(_ these: [CGRect]) -> CampusFrame {
            let box = union(these), points = scale(these)
            return CampusFrame(
                x: box.midX - (Self.air.left - Self.air.right) / 2 / points,
                y: box.midY - (Self.air.top - Self.air.bottom) / 2 / points,
                side: max(shorter / points, CampusMapGeometry.minimumSide)
            )
        }
        /// The best that can be shown leaving `count` buildings out.
        func without(_ count: Int) -> [CGRect]? {
            guard boxes.count - count >= 3 else { return nil }
            var sets: [Set<Int>] = [[]]
            for _ in 0..<count {
                sets = sets.flatMap { set in boxes.indices.filter { $0 > set.max() ?? -1 }.map { set.union([$0]) } }
            }
            return sets.map { out in boxes.indices.filter { !out.contains($0) }.map { boxes[$0] } }
                .max { scale($0) < scale($1) }
        }

        var shown = boxes
        let all = scale(boxes), one = without(1), two = without(2)
        if let two, scale(two) >= all * 1.5, scale(two) >= (one.map(scale) ?? all) * 1.3 {
            shown = two
        } else if let one, scale(one) >= all * 1.3 {
            shown = one
        }
        home = frame(shown)
        full = frame(boxes)
        limits = union(boxes)
    }

    private func held(_ frame: CampusFrame) -> CampusFrame {
        let side = min(max(frame.side, CampusMapGeometry.minimumSide), max(full.side, home.side))
        var x = min(max(frame.x, limits.minX), limits.maxX)
        var y = min(max(frame.y, limits.minY), limits.maxY)
        // Never only streets: the nearest building stays in sight.
        if let near = nearest(CGPoint(x: x, y: y)) {
            let reach = side * 0.4
            x = min(max(x, near.x - reach), near.x + reach)
            y = min(max(y, near.y - reach), near.y + reach)
        }
        return CampusFrame(x: x, y: y, side: side)
    }

    private func nearest(_ point: CGPoint) -> CGPoint? {
        centres.values.min { hypot($0.x - point.x, $0.y - point.y) < hypot($1.x - point.x, $1.y - point.y) }
    }

    /// Nearer for a `factor` above one, towards the chosen building or else the one closest to the middle.
    func zoomed(_ frame: CampusFrame, by factor: CGFloat, toward chosen: String? = nil) -> CampusFrame {
        guard factor > 0 else { return frame }
        let side = min(max(frame.side / factor, CampusMapGeometry.minimumSide), max(full.side, home.side))
        if factor < 1 {
            return held(side >= full.side ? full : CampusFrame(x: frame.x, y: frame.y, side: side))
        }
        guard let anchor = chosen.flatMap({ centres[$0] }) ?? nearest(CGPoint(x: frame.x, y: frame.y)) else {
            return held(CampusFrame(x: frame.x, y: frame.y, side: side))
        }
        let left = side / frame.side
        return held(CampusFrame(x: anchor.x + (frame.x - anchor.x) * left, y: anchor.y + (frame.y - anchor.y) * left, side: side))
    }

    /// The frame that leaves a building in sight above a card `covered` points tall.
    func revealing(_ code: String, from frame: CampusFrame, in size: CGSize, covered: CGFloat) -> CampusFrame {
        let shorter = min(size.width, size.height)
        guard let centre = centres[code], shorter > 0 else { return frame }
        return CampusFrame(x: centre.x, y: centre.y + covered / 2 * frame.side / shorter, side: frame.side)
    }

    /// The ground follows a finger that moved `distance` points over a view of `size`.
    func panned(_ frame: CampusFrame, by distance: CGSize, in size: CGSize) -> CampusFrame {
        let shorter = min(size.width, size.height)
        guard shorter > 0 else { return frame }
        let metres = frame.side / shorter
        return held(CampusFrame(x: frame.x - distance.width * metres, y: frame.y - distance.height * metres, side: frame.side))
    }

    /// The building under a point of the view: the one whose roof holds it, or else the nearest within a fingertip.
    static func building(at point: CGPoint, in size: CGSize, frame: CampusFrame, of geometry: CampusMapGeometry) -> String? {
        let onScreen = geometry.buildings.map { shape in
            (code: shape.code, rings: shape.rings.map { $0.map { frame.place($0, in: size) } })
        }
        if let hit = onScreen.first(where: { building in
            building.rings.contains { ring in
                var path = Path()
                path.addLines(ring)
                path.closeSubpath()
                return path.contains(point)
            }
        }) { return hit.code }
        let near = onScreen.map { building -> (code: String, distance: CGFloat) in
            let box = CampusMapGeometry.box(building.rings.flatMap { $0 })
            return (building.code, hypot(max(box.minX - point.x, 0, point.x - box.maxX), max(box.minY - point.y, 0, point.y - box.maxY)))
        }.min { $0.distance < $1.distance }
        guard let near, near.distance <= 22 else { return nil }
        return near.code
    }
}

/// Where the pointers to the buildings out of sight go: on the edge, as near as they can to the side their building
/// is on, never over each other, a control or a building in sight. Pure arithmetic.
enum CampusPointers {
    struct Wanted {
        let code: String
        /// Where the building falls, beyond the view.
        let at: CGPoint
        let size: CGSize
    }

    /// The buildings of which nothing is in sight.
    static func outOfSight(_ geometry: CampusMapGeometry, frame: CampusFrame, in size: CGSize) -> [CampusMapGeometry.Shape] {
        let view = CGRect(origin: .zero, size: size)
        return geometry.buildings.filter { building in
            let roof = CampusMapGeometry.box(building.rings.flatMap { $0 }.map { frame.place($0, in: size) })
            return !view.intersects(roof)
        }
    }

    static func chip(_ centre: CGPoint, _ size: CGSize) -> CGRect {
        CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height)
    }

    /// Whether `box` is over any of a roof whose outline is `ring`: an edge runs through it, or it lies inside.
    static func covers(_ ring: [CGPoint], _ box: CGRect) -> Bool {
        guard let last = ring.last else { return false }
        if zip([last] + ring, ring).contains(where: { CampusMapLabels.crosses(CampusMapLabels.Leader(start: $0, end: $1), [box]) }) { return true }
        var roof = Path()
        roof.addLines(ring)
        roof.closeSubpath()
        return roof.contains(CGPoint(x: box.midX, y: box.midY))
    }

    /// The middle of each pointer. One with no free place anywhere is left out: its building is a search away,
    /// and a pointer over another building would name it wrong.
    /// `preferablyOff` (the buildings' names) is kept clear while there is room, and given up before a pointer is.
    static func place(
        _ wanted: [Wanted], in size: CGSize, blocked: [CGRect], roofs: [[CGPoint]], preferablyOff: [CGRect] = []
    ) -> [String: CGPoint] {
        var taken = blocked, placed: [String: CGPoint] = [:]
        for one in wanted {
            let low = CGPoint(x: one.size.width / 2 + 4, y: one.size.height / 2)
            let high = CGPoint(x: max(size.width - low.x, low.x), y: max(size.height - one.size.height / 2 - 20, low.y))
            let best = CGPoint(x: min(max(one.at.x, low.x), high.x), y: min(max(one.at.y, low.y), high.y))
            var edge = [best]
            for x in stride(from: low.x, through: high.x, by: 6) { edge += [CGPoint(x: x, y: low.y), CGPoint(x: x, y: high.y)] }
            for y in stride(from: low.y, through: high.y, by: 6) { edge += [CGPoint(x: low.x, y: y), CGPoint(x: high.x, y: y)] }
            let near = edge.sorted { hypot($0.x - best.x, $0.y - best.y) < hypot($1.x - best.x, $1.y - best.y) }
            func free(_ point: CGPoint, off soft: [CGRect]) -> Bool {
                let box = chip(point, one.size).insetBy(dx: -2, dy: -2)
                return !taken.contains { $0.intersects(box) } && !soft.contains { $0.intersects(box) }
                    && !roofs.contains { covers($0, box) }
            }
            guard let spot = near.first(where: { free($0, off: preferablyOff) }) ?? near.first(where: { free($0, off: []) })
            else { continue }
            placed[one.code] = spot
            taken.append(chip(spot, one.size))
        }
        return placed
    }
}

/// Mapa's view of the whole campus: drag it, pinch it, touch a building. The buildings' chips below say the same to
/// whoever cannot see or pinch the drawing.
struct CampusExplorer: View {
    let geometry: CampusMapGeometry
    /// What the buildings are, for their address and floors; the drawing only has their shapes.
    var buildings: [Building] = []
    /// "Ver pisos" of the chosen building.
    let onFloors: (String) -> Void
    /// Called once the opening, all eight seen and then nearer, is over or cut.
    let onOpened: () -> Void

    @State private var frame: CampusFrame?
    /// The frame as it was when a drag or a pinch began: each keeps its own, as both can happen at once.
    @State private var dragStart: CampusFrame?
    @State private var pinchStart: CampusFrame?
    /// False again also when the system cancels the gesture, which `onEnded` does not hear of.
    @GestureState private var dragging = false
    @GestureState private var pinching = false
    @State private var chosen: String?
    @State private var cardHeight: CGFloat = 230
    @State private var creditHeight: CGFloat = 30
    /// The whole campus is shown for a moment before coming nearer.
    @State private var opening: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(geometry: CampusMapGeometry, buildings: [Building] = [], opens: Bool = false, onOpened: @escaping () -> Void = {}, onFloors: @escaping (String) -> Void) {
        self.geometry = geometry
        self.buildings = buildings
        self.onOpened = onOpened
        self.onFloors = onFloors
        _opening = State(initialValue: opens)
    }

    /// The building with the most floors: where a zoom goes when nothing is chosen.
    private var main: String? { BuildingShortcuts.ordered(buildings).first?.code }

    /// Towards the chosen one, else the main one while it is in sight, else whatever is nearest.
    private func anchor(_ shown: CampusFrame, _ size: CGSize) -> String? {
        if let chosen { return chosen }
        let gone = CampusPointers.outOfSight(geometry, frame: shown, in: size).map(\.code)
        return main.flatMap { gone.contains($0) ? nil : $0 }
    }

    var body: some View {
        GeometryReader { proxy in
            let viewport = CampusViewport(geometry, size: proxy.size)
            let shown = frame ?? (opening && !reduceMotion ? viewport.full : viewport.home)
            // No name goes under the credit and the bar at the foot.
            CampusMapCanvas(
                geometry: geometry, focus: CampusMapFocus(target: chosen, color: "#D51A65"), frame: shown,
                fades: EdgeInsets(top: 0, leading: 0, bottom: 24, trailing: 0), named: true
            )
                .equatable()
                .contentShape(Rectangle())
                .onTapGesture { point in
                    opened()
                    withAnimation(reduceMotion ? nil : .snappy) {
                        chosen = CampusViewport.building(at: point, in: proxy.size, frame: shown, of: geometry)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .updating($dragging) { _, held, _ in held = true }
                        .onChanged { drag in
                            opened()
                            let start = dragStart ?? shown
                            dragStart = start
                            let from = CampusFrame(x: start.x, y: start.y, side: shown.side)
                            frame = viewport.panned(from, by: drag.translation, in: proxy.size)
                        }
                )
                .simultaneousGesture(
                    MagnifyGesture()
                        .updating($pinching) { _, held, _ in held = true }
                        .onChanged { pinch in
                            opened()
                            let start = pinchStart ?? shown
                            pinchStart = start
                            let from = CampusFrame(x: shown.x, y: shown.y, side: start.side)
                            frame = viewport.zoomed(from, by: pinch.magnification, toward: anchor(shown, proxy.size))
                        }
                )
                .onChange(of: dragging) { _, held in if !held { dragStart = nil } }
                .onChange(of: pinching) { _, held in if !held { pinchStart = nil } }
                .accessibilityElement()
                .accessibilityLabel("Mapa del campus")
                .accessibilityHint("Elige un edificio en los botones de abajo")
                .accessibilityAddTraits(.isImage)
                .overlay { pointers(shown, in: proxy.size) }
                .overlay(alignment: .bottomTrailing) {
                    if chosen == nil {
                        VStack(spacing: 8) {
                            zoomButton("plus", "Acercar") { move(to: viewport.zoomed(shown, by: 1.5, toward: anchor(shown, proxy.size))) }
                            zoomButton("minus", "Alejar") { move(to: viewport.zoomed(shown, by: 1 / 1.5)) }
                        }
                        .padding(12)
                        .padding(.bottom, 24)
                    }
                }
                .onChange(of: chosen) { _, code in reveal(code, viewport, shown, proxy.size) }
                .onChange(of: cardHeight) { reveal(chosen, viewport, shown, proxy.size) }
        }
        .clipped()
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if let building = geometry.building(chosen) {
                    // With large text the card may be taller than the map: then what it says scrolls and "Ver pisos"
                    // stays under it.
                    ViewThatFits(in: .vertical) {
                        card { details(building); floorsButton(building) }
                        card { ScrollView { details(building) }; floorsButton(building) }
                    }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                }
                // The licence of the city's data (CC BY 4.0) asks to be named where the map is shown.
                CampusCredit(text: geometry.credit)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { creditHeight = $0 }
            }
            .padding(.horizontal, KMetrics.screenPadding)
            .padding(.bottom, 6)
        }
        .sensoryFeedback(.selection, trigger: chosen)
        .task {
            guard opening else { return }
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, opening else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.9)) { opening = false }
            onOpened()
        }
    }

    /// A touch cuts the opening short.
    private func opened() {
        guard opening else { return }
        opening = false
        onOpened()
    }

    private func reveal(_ code: String?, _ viewport: CampusViewport, _ shown: CampusFrame, _ size: CGSize) {
        guard let code else { return }
        move(to: viewport.revealing(code, from: shown, in: size, covered: cardHeight))
    }

    /// The buildings out of sight, each pointed at from the edge it lies beyond.
    private func pointers(_ shown: CampusFrame, in size: CGSize) -> some View {
        let gone = CampusPointers.outOfSight(geometry, frame: shown, in: size)
        let font = KFont.uiFont(size: 11, weight: .semibold)
        let wanted = gone.map { building in
            let name = CampusIdentity.bundled.name(building.code, else: building.name) as NSString
            return CampusPointers.Wanted(
                code: building.code,
                at: shown.place(CGPoint(x: building.bounds.midX, y: building.bounds.midY), in: size),
                // The arrow, the gap and the air at both ends.
                size: CGSize(width: ceil(name.size(withAttributes: [.font: font]).width) + 40, height: 44)
            )
        }
        // The card of a chosen building, or else the zoom's buttons.
        let control = chosen == nil
            ? CGRect(x: size.width - 62, y: size.height - 140, width: 62, height: 140)
            : CGRect(x: 0, y: size.height - cardHeight - 30, width: size.width, height: cardHeight + 30)
        let out = Set(gone.map(\.code))
        let seen = geometry.buildings.filter { !out.contains($0.code) }
        let roofs = seen.flatMap { building in building.rings.map { ring in ring.map { shown.place($0, in: size) } } }
        // A small roof's sign is wider than the roof.
        let signs = seen.map { CampusMapCanvas.sign(on: CampusMapGeometry.box($0.rings.flatMap { $0 }.map { shown.place($0, in: size) })) }
        let credit = CGRect(x: 0, y: size.height - creditHeight - 8, width: size.width, height: creditHeight + 8)
        let names = CampusMapCanvas.nameBoxes(geometry, frame: shown, in: size, chosen: chosen, bottomFade: 24)
        // Both edges belong to tabs: the notices' on the left and the live event's on the right.
        let side = FloorRail.edgeClearance + 4
        let tabs = [CGRect(x: 0, y: 0, width: side, height: size.height), CGRect(x: size.width - side, y: 0, width: side, height: size.height)]
        let blocked = [control] + tabs + (chosen == nil ? [credit] : []) + signs
        let spots = CampusPointers.place(wanted, in: size, blocked: blocked, roofs: roofs, preferablyOff: names)
        return ZStack {
            ForEach(wanted, id: \.code) { one in
                if let spot = spots[one.code], let building = geometry.building(one.code) {
                    let identity = CampusIdentity.bundled.of(one.code)
                    Button { opened(); withAnimation(reduceMotion ? nil : .snappy) { chosen = one.code } } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "location.north.fill")
                                .rotationEffect(.radians(atan2(one.at.x - spot.x, spot.y - one.at.y)))
                            Text(CampusIdentity.bundled.name(one.code, else: building.name)).lineLimit(1)
                        }
                        .font(KFont.fixed(11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: one.size.width - 6, height: 30)
                        .background(identity.color, in: Capsule())
                        .frame(width: one.size.width, height: one.size.height)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("\(building.name), fuera de la vista")
                    .accessibilityHint("Muestra su tarjeta")
                    .position(spot)
                }
            }
        }
    }

    private func move(to next: CampusFrame) {
        opened()
        withAnimation(reduceMotion ? nil : .snappy) { frame = next }
    }

    private func zoomButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KColor.text)
                .frame(width: 44, height: 44)
                .background(KColor.surface, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding(KMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kCard(elevated: true)
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    private func floorsButton(_ building: CampusMapGeometry.Shape) -> some View {
        PrimaryButton(title: "Ver pisos", systemImage: "square.stack.3d.up") { onFloors(building.code) }
    }

    private func details(_ building: CampusMapGeometry.Shape) -> some View {
        let identity = CampusIdentity.bundled.of(building.code)
        let known = buildings.first { $0.code == building.code }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                BuildingMark(identity: identity, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(building.name).font(KType.section).foregroundStyle(KColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(identity.use).font(KType.meta).foregroundStyle(KColor.textSoft)
                    if let known {
                        Text(BuildingText.detailLines(known).joined(separator: " · ")).font(KType.meta).foregroundStyle(KColor.textSoft)
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(identity.services, id: \.name) { service in
                        VStack(spacing: 4) {
                            Image(systemName: service.symbol).font(.system(size: 18)).foregroundStyle(identity.color)
                                .frame(height: 22).accessibilityHidden(true)
                            Text(service.name).font(KFont.text(.caption2)).foregroundStyle(KColor.textSoft)
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Adentro: \(identity.services.map(\.name).joined(separator: ", "))")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Who the city's data comes from. Its licence (CC BY 4.0) asks to be named where the map is shown, so it stays,
/// but it grows only so far: at the largest sizes it covered the map it credits, and a touch goes through it.
struct CampusCredit: View {
    let text: String

    var body: some View {
        Text(text).font(KFont.text(.caption2)).foregroundStyle(KColor.textSoft)
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .allowsHitTesting(false)
    }
}

/// A building's sign: its symbol on its colour.
struct BuildingMark: View {
    let identity: CampusIdentity.Building
    var size: CGFloat = 28

    var body: some View {
        HStack(spacing: 1) {
            Image(systemName: identity.symbol)
            if let mark = identity.mark { Text(mark) }
        }
            .font(.system(size: size * (identity.mark == nil ? 0.46 : 0.36), weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(identity.color, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The campus's buildings in a row, each with its sign: the key to the drawing's colours and a way in for whoever
/// does not touch it.
struct BuildingShortcuts: View {
    let buildings: [Building]
    let onChoose: (String) -> Void

    /// The ones with more floors first, as they are the ones looked for; the map's order among equals.
    static func ordered(_ buildings: [Building]) -> [Building] {
        buildings.enumerated()
            .sorted { $0.element.floors.count == $1.element.floors.count ? $0.offset < $1.offset : $0.element.floors.count > $1.element.floors.count }
            .map(\.element)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.ordered(buildings)) { building in
                    let identity = CampusIdentity.bundled.of(building.code)
                    Button { onChoose(building.code) } label: {
                        HStack(spacing: 8) {
                            BuildingMark(identity: identity)
                            Text(CampusIdentity.bundled.name(building.code, else: building.name))
                                .font(KType.body).foregroundStyle(KColor.text)
                        }
                        .padding(.leading, 8).padding(.trailing, 14)
                        .frame(minHeight: 44)
                        .background(KColor.surface, in: Capsule())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(BuildingText.menuTitle(building))
                }
            }
            .padding(.horizontal, KMetrics.screenPadding)
        }
    }
}
