import SwiftUI

/// The style's colours for one theme, read once rather than on every frame.
struct FloorPalette {
    let background, floor, spaceStroke, corridor, door, outline: Color
    let label, labelHalo, iconFill, iconGlyph, selection: Color
    let selectionFillAlpha: Double
    private let categories: [String: Color]
    private let fallback: Color

    init(_ style: MapStyle, dark: Bool) {
        background = Self.colour(style.floor.pick(dark: dark).background)
        floor = Self.colour(style.floor.pick(dark: dark).fill)
        spaceStroke = Self.colour(style.spaces.stroke(dark: dark))
        corridor = Self.colour(style.corridors.color(dark: dark))
        door = Self.colour(style.doors.color(dark: dark))
        outline = Self.colour(style.outline.color(dark: dark))
        label = Self.colour(style.labels.colors(dark: dark).color)
        labelHalo = Self.colour(style.labels.colors(dark: dark).halo)
        iconFill = Self.colour(style.icons.colors(dark: dark).fill)
        iconGlyph = Self.colour(style.icons.colors(dark: dark).glyph)
        selection = Self.colour(style.selection.colors(dark: dark).stroke)
        selectionFillAlpha = style.selection.colors(dark: dark).fillAlpha
        categories = style.categories.mapValues { Self.colour($0.pick(dark: dark)) }
        fallback = Self.colour(style.categoryColor(nil, dark: dark))
    }

    func category(_ category: String?) -> Color { category.flatMap { categories[$0] } ?? fallback }

    /// A colour the style spells wrong is magenta, so it is seen and fixed, never invisible.
    private static func colour(_ hex: String) -> Color { rgb(of: hex).map(Color.init(hex:)) ?? .pink }
}

/// Any floor, drawn from what the map API answers with the shared style (docs/design/MAP-STYLE.md):
/// nothing here knows a building, a floor or a room. The layers follow the style's order and any it
/// does not know are skipped, so a later one, such as a route, only needs its name in the style and
/// its case here.
enum FloorPainter {

    /// The distance from a label or an icon to the next, in points.
    private static let labelGap = 2.0
    /// How much of an icon's round mark its glyph takes up.
    private static let glyphShare = 0.7

    private struct Mark {
        let symbol: String?
        let label: String?
        let font: Font
    }

    /// `textScale` is how much larger the system's text size is than the standard one: the plan's
    /// labels follow it, so they stay readable with large text.
    static func draw(
        _ plan: FloorPlan, style: MapStyle, palette: FloorPalette, view: FloorViewport, size: CGSize,
        selected: String?, textScale: Double, in context: inout GraphicsContext
    ) {
        // A floor nobody has traced yet has no outside: all of it is floor, not a box on a background.
        let traced = plan.outline.count >= 3
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(traced ? palette.background : palette.floor))
        let marks = style.layers.contains("icons") || style.layers.contains("labels")
            ? placeMarks(plan, style: style, view: view, size: size, textScale: textScale, in: context) : []
        for layer in style.layers {
            switch layer {
            case "floor":
                if traced { context.fill(path(plan.outline, view), with: .color(palette.floor)) }
            case "spaces":
                for space in plan.placed {
                    let shape = path(space.shape, view)
                    context.fill(shape, with: .color(palette.category(space.category)))
                    context.stroke(shape, with: .color(palette.spaceStroke), lineWidth: style.spaces.strokeWidthDp)
                }
            case "corridors":
                for corridor in plan.corridors where corridor.path.count >= 2 {
                    context.stroke(
                        path(corridor.path, view, close: false), with: .color(palette.corridor),
                        style: SwiftUI.StrokeStyle(lineWidth: style.corridors.widthDp, lineCap: .round, lineJoin: .round)
                    )
                }
            case "doors":
                for door in plan.placed.flatMap(\.doors) {
                    var line = Path()
                    line.move(to: point(door.from, view))
                    line.addLine(to: point(door.to, view))
                    context.stroke(line, with: .color(palette.door), lineWidth: style.doors.widthDp)
                }
            case "outline":
                if traced { context.stroke(path(plan.outline, view), with: .color(palette.outline), lineWidth: style.outline.widthDp) }
            case "icons":
                for mark in marks { if let box = mark.icon, let symbol = mark.item.symbol { drawIcon(symbol, box, palette, in: &context) } }
            case "labels":
                for mark in marks { if let box = mark.box, let text = mark.item.label { drawLabel(text, mark.item.font, box, palette, in: &context) } }
            case "selection":
                if let space = plan.placed.first(where: { $0.code == selected }) {
                    let shape = path(space.shape, view)
                    context.fill(shape, with: .color(palette.selection.opacity(palette.selectionFillAlpha)))
                    context.stroke(shape, with: .color(palette.selection), style: SwiftUI.StrokeStyle(lineWidth: style.selection.widthDp, lineJoin: .round))
                }
            default:
                break
            }
        }
    }

    /// The icons and labels that fit at this zoom, in the style's priority: an icon at the anchor
    /// with the label just below it, or the label alone centred there.
    private static func placeMarks(
        _ plan: FloorPlan, style: MapStyle, view: FloorViewport, size: CGSize, textScale: Double, in context: GraphicsContext
    ) -> [LabelCandidate<Mark>] {
        let font = Font.system(size: FloorLabels.size(zoom: view.zoom, style: style.labels) * textScale, weight: .medium)
        let iconSize = style.icons.sizeDp
        let candidates: [LabelCandidate<Mark>] = plan.placed.compactMap { space in
            guard let anchor = FloorLabels.anchor(space), let box = space.box else { return nil }
            let symbol = FloorIcons.symbol(for: space.typeCode, in: style)
            let text = FloorLabels.text(space)
            guard symbol != nil || text != nil else { return nil }
            let x = view.screenX(anchor.x), y = view.screenY(anchor.y)
            let icon = symbol.map { _ in LabelBox.centred(x: x, y: y, width: iconSize, height: iconSize) }
            let label = text.map { text -> LabelBox in
                let measured = context.resolve(Text(text).font(font)).measure(in: CGSize(width: 10_000, height: 10_000))
                if let icon { return FloorLabels.below(icon, width: measured.width, height: measured.height, gap: labelGap) }
                return .centred(x: x, y: y, width: measured.width, height: measured.height)
            }
            return LabelCandidate(
                item: Mark(symbol: symbol, label: text, font: font), box: label,
                spaceWidth: Double(box.width) * view.scale, rank: style.labelRank(space), icon: icon
            )
        }
        let screen = LabelBox(left: 0, top: 0, right: size.width, bottom: size.height)
        return FloorLabels.place(candidates, hideWhenWiderThanSpace: style.labels.hideWhenWiderThanSpace, view: screen)
    }

    /// A round mark in the icons' fill with the type's glyph on it.
    private static func drawIcon(_ symbol: String, _ box: LabelBox, _ palette: FloorPalette, in context: inout GraphicsContext) {
        let rect = CGRect(x: box.left, y: box.top, width: box.width, height: box.width)
        context.fill(Path(ellipseIn: rect), with: .color(palette.iconFill))
        var glyph = context.resolve(Image(systemName: symbol))
        glyph.shading = .color(palette.iconGlyph)
        let side = box.width * glyphShare
        // A symbol keeps its own proportions inside the square it is given.
        let fitted = min(side / max(glyph.size.width, 1), side / max(glyph.size.height, 1))
        let size = CGSize(width: glyph.size.width * fitted, height: glyph.size.height * fitted)
        context.draw(glyph, in: CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height))
    }

    /// A label with a halo: the text in the halo colour round the text, then the text.
    private static func drawLabel(_ text: String, _ font: Font, _ box: LabelBox, _ palette: FloorPalette, in context: inout GraphicsContext) {
        let at = CGPoint(x: box.left, y: box.top)
        var halo = context.resolve(Text(text).font(font))
        halo.shading = .color(palette.labelHalo)
        for (dx, dy) in [(-1.5, 0.0), (1.5, 0), (0, -1.5), (0, 1.5), (-1.1, -1.1), (1.1, -1.1), (-1.1, 1.1), (1.1, 1.1)] {
            context.draw(halo, at: CGPoint(x: at.x + dx, y: at.y + dy), anchor: .topLeading)
        }
        var fill = context.resolve(Text(text).font(font))
        fill.shading = .color(palette.label)
        context.draw(fill, at: at, anchor: .topLeading)
    }

    private static func point(_ p: MapPoint, _ view: FloorViewport) -> CGPoint {
        CGPoint(x: view.screenX(Double(p.x)), y: view.screenY(Double(p.y)))
    }

    private static func path(_ points: [MapPoint], _ view: FloorViewport, close: Bool = true) -> Path {
        var path = Path()
        for (i, p) in points.enumerated() {
            if i == 0 { path.move(to: point(p, view)) } else { path.addLine(to: point(p, view)) }
        }
        if close { path.closeSubpath() }
        return path
    }
}
