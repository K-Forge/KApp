import CoreGraphics

/// What the map of Inicio is centred on: a square of the ground, in metres, and its middle.
struct CampusFrame: Equatable {
    var x: CGFloat
    var y: CGFloat
    var side: CGFloat

    /// Where a point of the ground falls in a view of `size`. The whole square is always in sight: it takes the
    /// shorter side of the view, and the longer one shows more of the city.
    func place(_ point: CGPoint, in size: CGSize) -> CGPoint {
        let scale = min(size.width, size.height) / side
        return CGPoint(x: size.width / 2 + (point.x - x) * scale, y: size.height / 2 + (point.y - y) * scale)
    }
}

/// The campus and the city around it, ready to draw: the map service's `[lon, lat]` rings laid on a plane in metres,
/// east to the right and north up. Pure arithmetic, so it is tested without a screen. It draws only what the service
/// sent: a building without a footprint is not in it.
struct CampusMapGeometry: Equatable {
    struct Shape: Equatable {
        let code: String
        let name: String
        let rings: [[CGPoint]]

        /// The box around every part.
        var bounds: CGRect { CampusMapGeometry.box(rings.flatMap { $0 }) }
    }

    struct Street: Equatable {
        let name: String
        let path: [CGPoint]
    }

    let blocks: [[CGPoint]]
    let roadways: [[CGPoint]]
    let streets: [Street]
    let buildings: [Shape]
    /// Who the city's data comes from, to be shown with the map.
    let credit: String

    /// The narrowest square shown, so one small building still has its block around it.
    static let minimumSide: CGFloat = 70

    /// Nil when no building of the ground's campus has a footprint: there is no map to draw.
    init?(ground: CampusGround, buildings: [Building]) {
        let here = buildings.filter { $0.campus == ground.campus }
        let corners = here.flatMap(\.footprint).flatMap(\.ring).filter { $0.count == 2 }
        guard !corners.isEmpty else { return nil }
        // A campus is small enough for the plane through its middle to stand in for the earth.
        let lon = corners.map { $0[0] }.reduce(0, +) / Double(corners.count)
        let lat = corners.map { $0[1] }.reduce(0, +) / Double(corners.count)
        let eastPerDegree = 111_320 * cos(lat * .pi / 180)
        func plane(_ ring: [[Double]]) -> [CGPoint] {
            ring.filter { $0.count == 2 }.map { CGPoint(x: ($0[0] - lon) * eastPerDegree, y: (lat - $0[1]) * 110_540) }
        }
        blocks = ground.blocks.map(plane)
        roadways = (ground.roadways ?? []).map(plane)
        streets = (ground.streets ?? []).map { Street(name: $0.name, path: plane($0.path)) }
        credit = ground.source
        self.buildings = here.compactMap { building in
            let rings = building.footprint.map { plane($0.ring) }.filter { $0.count > 2 }
            return rings.isEmpty ? nil : Shape(code: building.code, name: building.name, rings: rings)
        }
    }

    func building(_ code: String?) -> Shape? {
        buildings.first { $0.code == code }
    }

    /// Around the target and, when the person comes from another building, both. With neither, the whole campus.
    func frame(target: String?, origin: String?) -> CampusFrame {
        let focus = [building(target), building(origin)].compactMap { $0 }
        let box = Self.box((focus.isEmpty ? buildings : focus).flatMap { $0.rings.flatMap { $0 } })
        // Air around it, less when two buildings already fill the view.
        let factor: CGFloat = focus.isEmpty ? 1.2 : focus.count > 1 ? 1.75 : 1.9
        let side = max(box.width, box.height, Self.minimumSide) * factor
        // A little above the middle of what is shown: the headline covers the bottom of the map.
        return CampusFrame(x: box.midX, y: box.midY - side * 0.05, side: side)
    }

    static func box(_ points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .zero }
        return points.reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
    }
}
