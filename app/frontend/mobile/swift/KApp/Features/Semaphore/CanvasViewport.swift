import Foundation

/// Where the semáforo canvas sits in its view (#311). The canvas is laid out once, in points at
/// zoom 1; moving and zooming only change these three numbers, which the screen applies to one
/// layer, so nothing is measured again on a frame. A content point `(x, y)` is at
/// `(x * density * zoom + offsetX, y * density * zoom + offsetY)` in the view's units.
struct CanvasViewport: Equatable {
    var zoom: Double
    var offsetX: Double
    var offsetY: Double

    /// The view the canvas is shown in, and the canvas itself. `contentWidth` and `contentHeight`
    /// are the canvas at zoom 1; the rest are in the view's units.
    struct Frame: Equatable {
        var viewWidth: Double
        var viewHeight: Double
        var contentWidth: Double
        var contentHeight: Double
        var density: Double
        /// What the fixed headings and the floating controls take at the top.
        var topInset: Double
        /// And at the bottom.
        var bottomInset: Double

        /// The zoom that shows the whole canvas, which is also as far out as it goes.
        var fitZoom: Double {
            min(
                viewWidth / ((contentWidth + CanvasViewport.fitMargin) * density),
                max(viewHeight - topInset - bottomInset, 1) / (max(contentHeight, 1) * density)
            )
        }
        var minZoom: Double { min(fitZoom * 0.9, CanvasViewport.readableZoom) }
        var maxZoom: Double { CanvasViewport.maxZoom }
    }

    static let maxZoom = 1.8
    /// How much of the view may be empty beside the canvas, as a share of it.
    static let edgeSlack = 0.25
    /// The size the prototype opens at: names are readable.
    static let readableZoom = 0.9
    static let farZoom = 0.5
    static let doubleTapZoom = 1.6
    static let buttonZoom = 1.35
    /// Points of air around the canvas when it is fitted.
    private static let fitMargin = 10.0

    func screenX(_ frame: Frame, _ x: Double) -> Double { x * frame.density * zoom + offsetX }
    func screenY(_ frame: Frame, _ y: Double) -> Double { y * frame.density * zoom + offsetY }

    /// The content point under the screen point `x`, `y`.
    func contentX(_ frame: Frame, _ x: Double) -> Double { (x - offsetX) / (frame.density * zoom) }
    func contentY(_ frame: Frame, _ y: Double) -> Double { (y - offsetY) / (frame.density * zoom) }

    /// Kept where the canvas cannot be lost: a quarter of the view at most is empty on any side, so
    /// a drag or a fling that goes too far stops at an edge instead of leaving a blank screen. At a
    /// zoom where all of it fits, it can still be moved a little, but never out of sight.
    func clamped(_ frame: Frame) -> CanvasViewport {
        let scale = frame.density * zoom
        let width = frame.contentWidth * scale
        let height = frame.contentHeight * scale
        let maxX = frame.viewWidth * Self.edgeSlack
        let maxY = frame.viewHeight * Self.edgeSlack
        return CanvasViewport(
            zoom: zoom,
            offsetX: min(max(offsetX, min(frame.viewWidth * (1 - Self.edgeSlack) - width, 0)), maxX),
            offsetY: min(max(offsetY, min(frame.viewHeight * (1 - Self.edgeSlack) - height, 0)), maxY)
        )
    }

    func panned(_ frame: Frame, dx: Double, dy: Double) -> CanvasViewport {
        CanvasViewport(zoom: zoom, offsetX: offsetX + dx, offsetY: offsetY + dy).clamped(frame)
    }

    /// Zoomed by `factor` around the screen point `px`, `py`, which stays under the fingers.
    func zoomed(_ frame: Frame, factor: Double, px: Double, py: Double) -> CanvasViewport {
        let next = min(max(zoom * factor, frame.minZoom), frame.maxZoom)
        let applied = next / zoom
        return CanvasViewport(zoom: next, offsetX: px - (px - offsetX) * applied, offsetY: py - (py - offsetY) * applied)
            .clamped(frame)
    }

    /// Moved, if it has to be, so `box` is seen in what the headings above and the card below
    /// (`bottomReserve` from the bottom) leave free: centred in it when it was behind either, or
    /// beyond a side. Left alone when it is already in plain sight.
    func revealed(_ frame: Frame, box: CanvasBox, bottomReserve: Double) -> CanvasViewport {
        let half = box.height * frame.density * zoom / 2
        let cx = screenX(frame, box.centreX)
        let cy = screenY(frame, box.centreY)
        let top = frame.topInset
        let bottom = frame.viewHeight - bottomReserve
        let dy = (cy - half < top || cy + half > bottom) ? (top + bottom) / 2 - cy : 0
        let reachX = box.width * frame.density * zoom / 2
        let dx = (cx - reachX < 0 || cx + reachX > frame.viewWidth) ? frame.viewWidth / 2 - cx : 0
        return (dx == 0 && dy == 0) ? self : panned(frame, dx: dx, dy: dy)
    }

    /// What to keep to come back to this place at another size of view: the point at its centre.
    func memory(_ frame: Frame) -> CanvasMemory {
        CanvasMemory(zoom: zoom, centreX: contentX(frame, frame.viewWidth / 2), centreY: contentY(frame, frame.viewHeight / 2))
    }

    /// Far out, a box is only its colour: names and credits do not fit.
    var isFar: Bool { zoom < Self.farZoom }

    /// Out far enough that tapping again goes back in, rather than out.
    func isOverview(_ frame: Frame) -> Bool {
        zoom < Self.readableZoom * 0.75 && zoom <= frame.fitZoom * 1.25
    }

    /// A double tap at `x`, `y`: in by `doubleTapZoom`, or back out to the whole canvas once close enough.
    func doubleTapped(_ frame: Frame, x: Double, y: Double) -> CanvasViewport {
        zoom >= frame.maxZoom * 0.9 ? Self.fitAll(frame) : zoomed(frame, factor: Self.doubleTapZoom, px: x, py: y)
    }

    /// The place `memory` kept, in a view that may have another size (the phone turned, or the
    /// student came back from another tab): the same point at the centre, at the same zoom.
    static func restore(_ frame: Frame, memory: CanvasMemory) -> CanvasViewport {
        let zoom = min(max(memory.zoom, frame.minZoom), frame.maxZoom)
        let scale = frame.density * zoom
        return CanvasViewport(
            zoom: zoom,
            offsetX: frame.viewWidth / 2 - memory.centreX * scale,
            offsetY: frame.viewHeight / 2 - memory.centreY * scale
        ).clamped(frame)
    }

    /// **Todo**: the whole canvas, centred under the headings.
    static func fitAll(_ frame: Frame) -> CanvasViewport {
        let zoom = min(max(frame.fitZoom, frame.minZoom), frame.maxZoom)
        let width = frame.contentWidth * frame.density * zoom
        return CanvasViewport(zoom: zoom, offsetX: (frame.viewWidth - width) / 2, offsetY: frame.topInset).clamped(frame)
    }

    /// Opens on a column (whose left edge is `columnLeft` and width `columnWidth`) at a readable
    /// size, centred sideways, just under the headings.
    static func opening(_ frame: Frame, columnLeft: Double, columnWidth: Double) -> CanvasViewport {
        let zoom = min(max(readableZoom, frame.minZoom), frame.maxZoom)
        let centre = (columnLeft + columnWidth / 2) * frame.density * zoom
        return CanvasViewport(zoom: zoom, offsetX: frame.viewWidth / 2 - centre, offsetY: frame.topInset).clamped(frame)
    }
}

/// Where the student was on the canvas: the zoom, and the point under the centre of the view.
struct CanvasMemory: Equatable {
    let zoom: Double
    let centreX: Double
    let centreY: Double
}

/// A course's box on the canvas, at zoom 1, for finding what a finger touched.
struct CanvasBox: Equatable {
    let code: String
    let left: Double
    let top: Double
    let width: Double
    let height: Double

    var centreX: Double { left + width / 2 }
    var centreY: Double { top + height / 2 }
}

extension CanvasViewport {
    /// The box a tap at the screen point `x`, `y` means. A box drawn smaller than `minTouch` across
    /// is still `minTouch` wide to a finger, so a tap on a far-out canvas selects the nearest course
    /// instead of missing; where two reach the same point, the nearer centre wins. Nothing within
    /// reach is nil.
    func boxAt(_ frame: Frame, boxes: [CanvasBox], x: Double, y: Double, minTouch: Double) -> CanvasBox? {
        let cx = contentX(frame, x)
        let cy = contentY(frame, y)
        let reach = max(minTouch / (frame.density * zoom), 0) / 2
        return boxes
            .filter { abs(cx - $0.centreX) <= max($0.width / 2, reach) && abs(cy - $0.centreY) <= max($0.height / 2, reach) }
            .min { distance(cx, cy, $0) < distance(cx, cy, $1) }
    }

    private func distance(_ cx: Double, _ cy: Double, _ box: CanvasBox) -> Double {
        hypot((cx - box.centreX) / box.width, (cy - box.centreY) / box.height)
    }
}
