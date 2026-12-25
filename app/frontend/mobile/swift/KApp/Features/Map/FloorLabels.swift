import Foundation

/// Which labels and icons a floor shows at a zoom, following the label rules in
/// `docs/design/MAP-STYLE.md`. The canvas measures the text; everything else is decided here.
enum FloorLabels {

    /// The contract's category for a space drawn on a plan whose use nobody knows yet.
    private static let unidentified = "OTHER"
    private static let fullSizeZoom = 4.0

    /// `doorCode`, else `name`. Never `code`: a generated code looks exactly like a real one. A
    /// space of the `OTHER` category with no door code has no label: it is drawn but not yet known,
    /// its name says only that, and its colour already does.
    static func text(_ space: FloorSpace) -> String? {
        if let door = space.doorCode, !door.trimmingCharacters(in: .whitespaces).isEmpty { return door }
        if space.category == unidentified { return nil }
        return space.name.trimmingCharacters(in: .whitespaces).isEmpty ? nil : space.name
    }

    /// `labelPoint` when the answer has it, else the centre of the space's bounds.
    static func anchor(_ space: FloorSpace) -> (x: Double, y: Double)? {
        if let point = space.labelPoint { return (Double(point.x), Double(point.y)) }
        return space.box.map { ($0.centreX, $0.centreY) }
    }

    /// The text size at `zoom`: the smallest at the fit, growing to the largest by zoom 4.
    static func size(zoom: Double, style: LabelsStyle) -> Double {
        let grown = min(max((zoom - 1) / (fullSizeZoom - 1), 0), 1)
        return style.minSizeSp + (style.maxSizeSp - style.minSizeSp) * grown
    }

    /// The labels and icons to draw out of `candidates`, in priority order. A label wider than its
    /// space is left out, so is one not wholly inside `view` (the screen) rather than cut at its
    /// edge, and so is one that would overlap a label or icon already placed. An icon follows the
    /// same rules except the width one, since an elevator is small at the fit and is the mark most
    /// worth seeing there; when its label is left out the icon stays, and the candidate comes back
    /// with no `box`.
    static func place<Item>(
        _ candidates: [LabelCandidate<Item>], hideWhenWiderThanSpace: Bool = true, view: LabelBox? = nil
    ) -> [LabelCandidate<Item>] {
        var placed: [LabelCandidate<Item>] = []
        var taken: [LabelBox] = []
        func free(_ box: LabelBox) -> Bool {
            (view?.contains(box) ?? true) && !taken.contains { $0.overlaps(box) }
        }
        for candidate in candidates.enumerated().sorted(by: { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }).map(\.element) {
            if let icon = candidate.icon, !free(icon) { continue }
            var label = candidate.box
            if let box = label, (hideWhenWiderThanSpace && box.width > candidate.spaceWidth) || !free(box) { label = nil }
            if candidate.icon == nil && label == nil { continue }
            var kept = candidate
            kept.box = label
            placed.append(kept)
            taken += [candidate.icon, label].compactMap { $0 }
        }
        return placed
    }

    /// Where a label `width` x `height` goes under an `icon`: centred below it, `gap` apart.
    static func below(_ icon: LabelBox, width: Double, height: Double, gap: Double) -> LabelBox {
        let centre = (icon.left + icon.right) / 2
        return LabelBox(left: centre - width / 2, top: icon.bottom + gap, right: centre + width / 2, bottom: icon.bottom + gap + height)
    }
}

/// A space's marks that could be drawn: its label's `box` on screen, if it has a label, the width
/// of its space there, its rank, and its `icon`'s box, if its type has one.
struct LabelCandidate<Item> {
    let item: Item
    var box: LabelBox?
    let spaceWidth: Double
    let rank: Int
    var icon: LabelBox?

    init(item: Item, box: LabelBox?, spaceWidth: Double, rank: Int, icon: LabelBox? = nil) {
        self.item = item
        self.box = box
        self.spaceWidth = spaceWidth
        self.rank = rank
        self.icon = icon
    }
}

/// A rectangle on screen, in points.
struct LabelBox: Equatable {
    let left: Double
    let top: Double
    let right: Double
    let bottom: Double

    var width: Double { right - left }

    func overlaps(_ other: LabelBox) -> Bool {
        left < other.right && other.left < right && top < other.bottom && other.top < bottom
    }

    /// Whether `other` lies wholly inside this box.
    func contains(_ other: LabelBox) -> Bool {
        other.left >= left && other.right <= right && other.top >= top && other.bottom <= bottom
    }

    /// A `width` x `height` box centred on (`x`, `y`).
    static func centred(x: Double, y: Double, width: Double, height: Double) -> LabelBox {
        LabelBox(left: x - width / 2, top: y - height / 2, right: x + width / 2, bottom: y + height / 2)
    }
}
