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

    /// A campus name's box: beside its roof, or further out when the neighbours leave no room, and never over a roof or
    /// another name. `led` says it ended up far enough to need a line back to its building, and that line runs clear of
    /// `names`: one passing behind another's name seems to belong to it. Nil when nowhere is clear.
    static func clear(_ text: CGSize, of roof: CGRect, in bounds: CGRect, avoiding avoid: [CGRect], names: [CGRect] = []) -> (box: CGRect, led: Bool)? {
        for reach in [CGFloat(0), 28, 60] {
            let anchor = roof.insetBy(dx: -reach, dy: -reach)
            for side in [Side.below, .above, .right, .left] {
                guard let box = box(text, beside: anchor, sides: [side], in: bounds, avoiding: avoid + names + [roof]) else { continue }
                let led = reach > 0
                if led, crosses(leader(from: roof, to: box), names) { continue }
                return (box, led)
            }
        }
        return nil
    }

    /// The line from a roof to its far name: from the roof's middle to the nearest point of the chip.
    static func leader(from roof: CGRect, to box: CGRect) -> (start: CGPoint, end: CGPoint) {
        let chip = chip(box)
        return (CGPoint(x: roof.midX, y: roof.midY), CGPoint(x: min(max(roof.midX, chip.minX), chip.maxX), y: min(max(roof.midY, chip.minY), chip.maxY)))
    }

    /// Whether the line runs over any of `rects`, looked at every couple of points.
    static func crosses(_ line: (start: CGPoint, end: CGPoint), _ rects: [CGRect]) -> Bool {
        let dx = line.end.x - line.start.x, dy = line.end.y - line.start.y
        let steps = max(Int(hypot(dx, dy) / 2), 1)
        return (0...steps).contains { step in
            let part = CGFloat(step) / CGFloat(steps)
            let point = CGPoint(x: line.start.x + dx * part, y: line.start.y + dy * part)
            return rects.contains { $0.contains(point) }
        }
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
