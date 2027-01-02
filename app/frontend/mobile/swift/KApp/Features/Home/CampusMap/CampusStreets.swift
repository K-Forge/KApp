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

    /// One name per street, on its longest stretch in sight. `near` is the ground by the university: seen from far,
    /// only the streets there are named.
    static func written(
        _ streets: [CampusMapGeometry.Street], frame: CampusFrame, in size: CGSize, near: CGRect?, length: CGFloat = 46
    ) -> [Written] {
        let view = CGRect(origin: .zero, size: size).insetBy(dx: 14, dy: 14)
        var best: [String: (length: CGFloat, written: Written)] = [:]
        for street in streets {
            for (a, b) in zip(street.path, street.path.dropFirst()) {
                if let near, !near.contains(CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)) { continue }
                let from = frame.place(a, in: size), to = frame.place(b, in: size)
                let centre = CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2)
                let stretch = hypot(to.x - from.x, to.y - from.y)
                guard stretch >= length, view.contains(centre), stretch > best[street.name]?.length ?? 0 else { continue }
                best[street.name] = (stretch, Written(text: short(street.name), centre: centre, angle: angle(from: from, to: to)))
            }
        }
        // The longest first, by name when equal, so the same view always writes the same.
        return best.sorted { $0.value.length == $1.value.length ? $0.key < $1.key : $0.value.length > $1.value.length }
            .map(\.value.written)
    }
}
