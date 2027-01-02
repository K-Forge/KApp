import CoreGraphics
import Foundation

/// The names of the streets on Mapa's campus: which are written, where and how tilted. Pure arithmetic.
enum CampusStreets {
    struct Written: Equatable {
        let text: String
        let centre: CGPoint
        /// In radians, never upside down.
        let angle: CGFloat
    }

    /// "Calle 63" as a sign says it: "Cl. 63".
    static func short(_ name: String) -> String {
        [("Avenida Calle ", "Av. Cl. "), ("Avenida Carrera ", "Av. Cra. "), ("Calle ", "Cl. "), ("Carrera ", "Cra. "), ("Diagonal ", "Dg. ")]
            .first { name.hasPrefix($0.0) }
            .map { $0.1 + name.dropFirst($0.0.count) } ?? name
    }

    static func angle(from: CGPoint, to: CGPoint) -> CGFloat {
        var angle = atan2(to.y - from.y, to.x - from.x)
        if angle > .pi / 2 { angle -= .pi }
        if angle <= -.pi / 2 { angle += .pi }
        return angle
    }

    /// Where each street's name could go, the best first: along its stretches in sight, the longest before. The drawing
    /// takes the first of each that is free. `near` is the ground by the university: seen from far, only the streets
    /// there are named.
    static func written(
        _ streets: [CampusMapGeometry.Street], frame: CampusFrame, in size: CGSize, near: CGRect?, length: CGFloat = 46
    ) -> [Written] {
        let view = CGRect(origin: .zero, size: size).insetBy(dx: 14, dy: 14)
        var found: [(length: CGFloat, part: Int, written: Written)] = []
        for street in streets {
            for (a, b) in zip(street.path, street.path.dropFirst()) {
                if let near, !near.contains(CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)) { continue }
                let from = frame.place(a, in: size), to = frame.place(b, in: size)
                let stretch = hypot(to.x - from.x, to.y - from.y)
                guard stretch >= length else { continue }
                // The middle first; either quarter when something is on it.
                for (part, share) in [CGFloat(0.5), 0.25, 0.75].enumerated() {
                    let centre = CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share)
                    guard view.contains(centre) else { continue }
                    found.append((stretch, part, Written(text: short(street.name), centre: centre, angle: angle(from: from, to: to))))
                }
            }
        }
        // By name when all else is equal, so the same view always writes the same.
        return found.sorted {
            $0.part != $1.part ? $0.part < $1.part : $0.length != $1.length ? $0.length > $1.length : $0.written.text < $1.written.text
        }
        .map(\.written)
    }
}
