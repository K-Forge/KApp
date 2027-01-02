import SwiftUI

/// How the campus is moved under the finger: pure arithmetic, so it is tested without a screen.
struct CampusViewport: Equatable {
    /// The whole campus: what is shown first, and the farthest one can go out.
    let home: CampusFrame
    /// What the centre can reach.
    let limits: CGRect

    init(_ geometry: CampusMapGeometry) {
        home = geometry.frame(target: nil, origin: nil)
        limits = CampusMapGeometry.box(geometry.buildings.flatMap { $0.rings.flatMap { $0 } })
    }

    private func held(_ frame: CampusFrame) -> CampusFrame {
        let side = min(max(frame.side, CampusMapGeometry.minimumSide), home.side)
        return CampusFrame(
            x: min(max(frame.x, limits.minX), limits.maxX),
            y: min(max(frame.y, limits.minY), limits.maxY),
            side: side
        )
    }

    /// Nearer for a `factor` above one, around the middle of the view.
    func zoomed(_ frame: CampusFrame, by factor: CGFloat) -> CampusFrame {
        guard factor > 0 else { return frame }
        return held(CampusFrame(x: frame.x, y: frame.y, side: frame.side / factor))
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

/// Mapa's view of the whole campus: drag it, pinch it, touch a building. The buildings' chips below say the same to
/// whoever cannot see or pinch the drawing.
struct CampusExplorer: View {
    let geometry: CampusMapGeometry
    /// What the buildings are, for their address and floors; the drawing only has their shapes.
    var buildings: [Building] = []
    /// "Ver pisos" of the chosen building.
    let onFloors: (String) -> Void

    @State private var frame: CampusFrame?
    /// The frame as it was when a drag or a pinch began: each keeps its own, as both can happen at once.
    @State private var dragStart: CampusFrame?
    @State private var pinchStart: CampusFrame?
    /// False again also when the system cancels the gesture, which `onEnded` does not hear of.
    @GestureState private var dragging = false
    @GestureState private var pinching = false
    @State private var chosen: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let viewport = CampusViewport(geometry)
        let shown = frame ?? viewport.home
        GeometryReader { proxy in
            // No name goes under the credit and the bar at the foot.
            CampusMapCanvas(
                geometry: geometry, focus: CampusMapFocus(target: chosen, color: "#D51A65"), frame: shown,
                fades: EdgeInsets(top: 0, leading: 0, bottom: 24, trailing: 0), named: true
            )
                .equatable()
                .contentShape(Rectangle())
                .onTapGesture { point in
                    withAnimation(reduceMotion ? nil : .snappy) {
                        chosen = CampusViewport.building(at: point, in: proxy.size, frame: shown, of: geometry)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .updating($dragging) { _, held, _ in held = true }
                        .onChanged { drag in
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
                            let start = pinchStart ?? shown
                            pinchStart = start
                            let from = CampusFrame(x: shown.x, y: shown.y, side: start.side)
                            frame = viewport.zoomed(from, by: pinch.magnification)
                        }
                )
                .onChange(of: dragging) { _, held in if !held { dragStart = nil } }
                .onChange(of: pinching) { _, held in if !held { pinchStart = nil } }
                .accessibilityElement()
                .accessibilityLabel("Mapa del campus")
                .accessibilityHint("Elige un edificio en los botones de abajo")
                .accessibilityAddTraits(.isImage)
        }
        .clipped()
        .overlay(alignment: .topTrailing) {
            VStack(spacing: 8) {
                zoomButton("plus", "Acercar") { move(to: viewport.zoomed(shown, by: 1.5)) }
                zoomButton("minus", "Alejar") { move(to: viewport.zoomed(shown, by: 1 / 1.5)) }
            }
            .padding(12)
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if let building = geometry.building(chosen) { card(building) }
                // The licence of the city's data (CC BY 4.0) asks to be named where the map is shown.
                Text(geometry.credit).font(KFont.text(.caption2)).foregroundStyle(KColor.textSoft)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, KMetrics.screenPadding)
            .padding(.bottom, 6)
        }
        .sensoryFeedback(.selection, trigger: chosen)
    }

    private func move(to next: CampusFrame) {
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

    private func card(_ building: CampusMapGeometry.Shape) -> some View {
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
            PrimaryButton(title: "Ver pisos", systemImage: "square.stack.3d.up") { onFloors(building.code) }
        }
        .padding(KMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(elevated: true)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }
}

/// A building's sign: its symbol on its colour.
struct BuildingMark: View {
    let identity: CampusIdentity.Building
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: identity.symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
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

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(buildings) { building in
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
