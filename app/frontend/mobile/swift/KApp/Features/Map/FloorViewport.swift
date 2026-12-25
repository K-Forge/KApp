import CoreGraphics

/// Where a floor's drawing sits on screen: a drawing point `(x, y)` is at `(x * scale + offsetX,
/// y * scale + offsetY)` in points. Every floor is in its own units, so a floor always starts fitted
/// to the screen and zoom is measured against that fit, never against the units.
struct FloorViewport: Equatable {
    var scale: Double
    var offsetX: Double
    var offsetY: Double
    /// The scale that fits the whole drawing: zoom 1.
    var fitScale: Double

    init(scale: Double, offsetX: Double, offsetY: Double, fitScale: Double? = nil) {
        self.scale = scale
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.fitScale = fitScale ?? scale
    }

    static let maxZoom = 8.0
    /// How much a double tap zooms in.
    static let doubleTapZoom = 2.0
    /// How much the + and - buttons zoom in and out.
    static let buttonZoom = 1.5
    /// How much of the view a focused space takes up, across its larger side.
    private static let focusShare = 0.35
    private static let zoomEpsilon = 0.01

    /// How far in from the fit: 1 at the start, up to `maxZoom`.
    var zoom: Double { scale / fitScale }

    func screenX(_ x: Double) -> Double { x * scale + offsetX }
    func screenY(_ y: Double) -> Double { y * scale + offsetY }

    /// The drawing point under the screen point: where a tap lands on the floor.
    func drawingX(_ x: Double) -> Double { (x - offsetX) / scale }
    func drawingY(_ y: Double) -> Double { (y - offsetY) / scale }

    func panned(dx: Double, dy: Double) -> FloorViewport {
        var moved = self
        moved.offsetX += dx
        moved.offsetY += dy
        return moved
    }

    /// Zoomed by `factor` around the screen point, which stays where it is under the fingers.
    /// Never further out than the fit, nor further in than `maxZoom`.
    func zoomed(_ factor: Double, pivotX: Double, pivotY: Double) -> FloorViewport {
        let next = min(max(scale * factor, fitScale), fitScale * Self.maxZoom)
        let applied = next / scale
        var zoomed = self
        zoomed.scale = next
        zoomed.offsetX = pivotX - (pivotX - offsetX) * applied
        zoomed.offsetY = pivotY - (pivotY - offsetY) * applied
        return zoomed
    }

    /// A pinch in progress: how much it has zoomed, around which point of the view.
    struct Pinch: Equatable {
        let magnification: Double
        let pivotX: Double
        let pivotY: Double
    }

    /// What the fingers show while they are down: the pinch's zoom first, then the drag's pan, the
    /// order the drawing is moved in whichever gesture started or ends first.
    func composed(panX: Double, panY: Double, pinch: Pinch?) -> FloorViewport {
        let zoomed = pinch.map { self.zoomed($0.magnification, pivotX: $0.pivotX, pivotY: $0.pivotY) } ?? self
        return zoomed.panned(dx: panX, dy: panY)
    }

    /// This viewport once a drag of `(dx, dy)` has ended while `pinch` is still going: the pan goes in
    /// divided by what the pinch has zoomed, so the pinch, which zooms before the pan is added, still
    /// shows the drawing where it was under the fingers instead of multiplying the pan.
    func afterPan(dx: Double, dy: Double, whilePinching pinch: Pinch?) -> FloorViewport {
        guard let pinch else { return panned(dx: dx, dy: dy) }
        let applied = zoomed(pinch.magnification, pivotX: pinch.pivotX, pivotY: pinch.pivotY).scale / scale
        return panned(dx: dx / applied, dy: dy / applied)
    }

    /// This viewport once a pinch has ended: the zoom is kept, and a drag still going stays on top.
    func afterPinch(_ pinch: Pinch) -> FloorViewport {
        zoomed(pinch.magnification, pivotX: pinch.pivotX, pivotY: pinch.pivotY)
    }

    /// This viewport's fit, brought in on `box` and centred on it: close enough that a room is easy
    /// to see, never so close that the rooms around it, which say where it is, are out of sight.
    func focused(on box: MapBounds, viewWidth: Double, viewHeight: Double) -> FloorViewport {
        let wanted = min(
            viewWidth * Self.focusShare / Double(max(box.width, 1)),
            viewHeight * Self.focusShare / Double(max(box.height, 1))
        )
        let next = min(max(wanted, fitScale), fitScale * Self.maxZoom)
        var focused = self
        focused.scale = next
        focused.offsetX = viewWidth / 2 - box.centreX * next
        focused.offsetY = viewHeight / 2 - box.centreY * next
        return focused
    }

    /// This viewport moved back, if it must be, so the middle of the VIEW is still over what is
    /// drawn (`bounds`). The floor can be dragged until any of its corners is in the middle of the
    /// view, which is as far as a close-up needs, and never so far that it is lost.
    func kept(_ bounds: MapBounds, viewWidth: Double, viewHeight: Double) -> FloorViewport {
        let x = min(max(drawingX(viewWidth / 2), Double(bounds.x)), Double(bounds.x + bounds.width))
        let y = min(max(drawingY(viewHeight / 2), Double(bounds.y)), Double(bounds.y + bounds.height))
        var kept = self
        kept.offsetX = viewWidth / 2 - x * scale
        kept.offsetY = viewHeight / 2 - y * scale
        return kept
    }

    /// A double tap: twice as close around that point, or back to `fit` once it is as close as it
    /// goes, so double taps alone can always get back out.
    func doubleTapped(x: Double, y: Double, fit: FloorViewport) -> FloorViewport {
        zoom >= Self.maxZoom - Self.zoomEpsilon ? fit : zoomed(Self.doubleTapZoom, pivotX: x, pivotY: y)
    }

    /// `bounds` of a drawing in a view, `padding` points in from every edge and centred.
    static func fit(bounds: MapBounds, viewWidth: Double, viewHeight: Double, padding: Double) -> FloorViewport {
        let roomX = max(viewWidth - 2 * padding, 1)
        let roomY = max(viewHeight - 2 * padding, 1)
        let scale = min(roomX / Double(max(bounds.width, 1)), roomY / Double(max(bounds.height, 1)))
        return FloorViewport(
            scale: scale,
            offsetX: (viewWidth - Double(bounds.width) * scale) / 2 - Double(bounds.x) * scale,
            offsetY: (viewHeight - Double(bounds.height) * scale) / 2 - Double(bounds.y) * scale
        )
    }
}
