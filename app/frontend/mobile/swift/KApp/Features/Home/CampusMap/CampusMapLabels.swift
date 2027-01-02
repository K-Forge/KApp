import CoreGraphics

/// Where the names of Inicio's map go, in points of the view. Pure arithmetic, so it is tested without a screen.
enum CampusMapLabels {
    enum Side: CaseIterable {
        case above, below, left, right

        var opposite: Side {
            switch self {
            case .above: .below
            case .below: .above
            case .left: .right
            case .right: .left
            }
        }
    }

    /// The air a chip keeps around its text.
    static let padding = CGSize(width: 6, height: 3)

    private static let gap: CGFloat = 8

    /// The side of `from` on which `to` mostly lies.
    static func side(of to: CGPoint, from: CGPoint) -> Side {
        let dx = to.x - from.x, dy = to.y - from.y
        if abs(dy) >= abs(dx) { return dy >= 0 ? .below : .above }
        return dx >= 0 ? .right : .left
    }

    /// The text's box beside `anchor`: the first of `sides` whose chip stays inside `bounds` and clear of `avoid`.
    /// Nil when none does.
    static func box(_ text: CGSize, beside anchor: CGRect, sides: [Side], in bounds: CGRect, avoiding avoid: [CGRect]) -> CGRect? {
        sides.lazy.map { place(text, beside: anchor, $0, in: bounds) }.first { box in
            let chip = chip(box)
            return bounds.contains(chip) && !avoid.contains { $0.intersects(chip) }
        }
    }

    /// A campus name to set: its roof as the view shows it and the size of its text.
    struct Named {
        let roof: CGRect
        let text: CGSize
    }

    /// The line from a roof to a name set away from it.
    struct Leader: Equatable {
        let start: CGPoint
        let end: CGPoint
    }

    struct Placed: Equatable {
        let box: CGRect
        /// Nil when the name sits right by its building.
        let line: Leader?
    }

    /// Where every campus name goes, in the order given. The rules hold for all of them at once: no name covers a roof or
    /// another name, no line crosses another line or runs over a name, and none is left out while a way exists. Only when
    /// there is none, on a view too small for them all, the last ones go without.
    static func layout(_ names: [Named], in bounds: CGRect) -> [Placed?] {
        let roofs = names.map(\.roof)
        let options = names.indices.map { candidates(names[$0], roofs: roofs, own: $0, in: bounds) }
        var wanted = names.indices.filter { !options[$0].isEmpty }
        while !wanted.isEmpty {
            var steps = 1500
            if let found = arrange(wanted.map { ($0, options[$0]) }, steps: &steps) {
                return names.indices.map { found[$0] }
            }
            wanted.removeLast()
        }
        return names.map { _ in nil }
    }

    /// The places one name could go, the best first: by its roof, then further out with a line.
    private static func candidates(_ name: Named, roofs: [CGRect], own: Int, in bounds: CGRect) -> [Placed] {
        let roof = name.roof
        let others = roofs.indices.filter { $0 != own }.map { roofs[$0] }
        var clean: [Placed] = [], overRoofs: [Placed] = []
        for reach in [CGFloat(0), 12, 24, 36, 48, 64, 80, 100, 120, 150] {
            let anchor = roof.insetBy(dx: -reach, dy: -reach)
            for side in [Side.below, .above, .right, .left] {
                let upright = side == .above || side == .below
                for slide in [CGFloat(0), -0.5, 0.5, -1, 1] {
                    let shifted = anchor.offsetBy(dx: upright ? slide * name.text.width : 0, dy: upright ? 0 : slide * name.text.height * 2)
                    let box = place(name.text, beside: shifted, side, in: bounds)
                    let chip = chip(box)
                    guard bounds.contains(chip), !roofs.contains(where: { $0.intersects(chip) }) else { continue }
                    // A name nearer to somebody else's roof would be read as theirs: it says whose it is with a line.
                    let led = reach > 0 || others.contains { distance($0, chip) < distance(roof, chip) }
                    let line = led ? leader(from: roof, to: box) : nil
                    let placed = Placed(box: box, line: line)
                    // Roofs whose box holds the line's start overlap this one: there is no leaving without crossing them.
                    if let line, crosses(line, others.filter { !$0.contains(line.start) }) {
                        overRoofs.append(placed)
                    } else {
                        clean.append(placed)
                    }
                }
            }
        }
        return clean + overRoofs
    }

    /// One place for each, all fitting together; the one with the fewest left is settled first. Nil when there is no such
    /// choice, or it was not found within `steps`.
    private static func arrange(_ open: [(Int, [Placed])], steps: inout Int) -> [Int: Placed]? {
        guard let next = open.indices.min(by: { open[$0].1.count < open[$1].1.count }) else { return [:] }
        let (index, options) = open[next]
        var rest = open
        rest.remove(at: next)
        for option in options {
            steps -= 1
            if steps < 0 { return nil }
            var left: [(Int, [Placed])] = []
            for (other, theirs) in rest {
                let fitting = theirs.filter { fit(option, $0) }
                if fitting.isEmpty { break }
                left.append((other, fitting))
            }
            guard left.count == rest.count, var found = arrange(left, steps: &steps) else { continue }
            found[index] = option
            return found
        }
        return nil
    }

    static func fit(_ a: Placed, _ b: Placed) -> Bool {
        let first = chip(a.box), second = chip(b.box)
        if first.intersects(second) { return false }
        if let line = a.line, crosses(line, [second.insetBy(dx: -2, dy: -2)]) { return false }
        if let line = b.line, crosses(line, [first.insetBy(dx: -2, dy: -2)]) { return false }
        if let one = a.line, let two = b.line, meet(one, two) { return false }
        return true
    }

    /// From the roof's middle to the nearest point of the chip.
    static func leader(from roof: CGRect, to box: CGRect) -> Leader {
        let chip = chip(box)
        return Leader(start: CGPoint(x: roof.midX, y: roof.midY),
                      end: CGPoint(x: min(max(roof.midX, chip.minX), chip.maxX), y: min(max(roof.midY, chip.minY), chip.maxY)))
    }

    /// Whether the line runs over any of `rects`: the part of it inside both of a rectangle's spans, if there is one.
    static func crosses(_ line: Leader, _ rects: [CGRect]) -> Bool {
        let dx = line.end.x - line.start.x, dy = line.end.y - line.start.y
        return rects.contains { rect in
            var from: CGFloat = 0, to: CGFloat = 1
            for (start, delta, low, high) in [(line.start.x, dx, rect.minX, rect.maxX), (line.start.y, dy, rect.minY, rect.maxY)] {
                if delta == 0 {
                    if start < low || start > high { return false }
                } else {
                    let a = (low - start) / delta, b = (high - start) / delta
                    from = max(from, min(a, b))
                    to = min(to, max(a, b))
                }
            }
            return from <= to
        }
    }

    /// Whether two lines cross, or pass so close that they would read as one.
    static func meet(_ a: Leader, _ b: Leader) -> Bool {
        func turn(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> CGFloat { (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) }
        if turn(a.start, a.end, b.start) * turn(a.start, a.end, b.end) < 0,
           turn(b.start, b.end, a.start) * turn(b.start, b.end, a.end) < 0 { return true }
        func near(_ p: CGPoint, _ line: Leader) -> Bool {
            let dx = line.end.x - line.start.x, dy = line.end.y - line.start.y
            let length = dx * dx + dy * dy
            let part = length > 0 ? min(max(((p.x - line.start.x) * dx + (p.y - line.start.y) * dy) / length, 0), 1) : 0
            return hypot(p.x - line.start.x - dx * part, p.y - line.start.y - dy * part) < 4
        }
        return near(a.start, b) || near(a.end, b) || near(b.start, a) || near(b.end, a)
    }

    private static func distance(_ a: CGRect, _ b: CGRect) -> CGFloat {
        hypot(max(a.minX - b.maxX, 0, b.minX - a.maxX), max(a.minY - b.maxY, 0, b.minY - a.maxY))
    }

    static func chip(_ box: CGRect) -> CGRect { box.insetBy(dx: -padding.width, dy: -padding.height) }

    /// Slid along its side to stay in the view; across it, only the gap decides.
    static func place(_ text: CGSize, beside anchor: CGRect, _ side: Side, in bounds: CGRect) -> CGRect {
        let x = min(max(anchor.midX - text.width / 2, bounds.minX + padding.width), bounds.maxX - text.width - padding.width)
        let y = min(max(anchor.midY - text.height / 2, bounds.minY + padding.height), bounds.maxY - text.height - padding.height)
        let origin = switch side {
        case .above: CGPoint(x: x, y: anchor.minY - gap - text.height)
        case .below: CGPoint(x: x, y: anchor.maxY + gap)
        case .left: CGPoint(x: anchor.minX - gap - padding.width - text.width, y: y)
        case .right: CGPoint(x: anchor.maxX + gap + padding.width, y: y)
        }
        return CGRect(origin: origin, size: text)
    }
}
