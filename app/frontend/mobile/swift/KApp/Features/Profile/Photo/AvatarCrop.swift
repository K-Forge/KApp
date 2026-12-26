import CoreGraphics

/// Where a picture sits inside Ajustar's square frame, and which part of it the photo keeps. Pure, so the arithmetic is
/// tested without a screen. Mirrors `ui/profile/AvatarCrop.kt`.
///
/// At `zoom` 1 the picture just covers the frame, its shorter side edge to edge, centred. `zoom` enlarges it from there, and
/// `offsetX`/`offsetY` move it, in frame points, from centred.
struct AvatarCrop: Equatable {
    static let maxZoom: CGFloat = 4

    let imageWidth: Int
    let imageHeight: Int
    let frame: CGFloat
    var zoom: CGFloat = 1
    var offsetX: CGFloat = 0
    var offsetY: CGFloat = 0

    init(imageWidth: Int, imageHeight: Int, frame: CGFloat, zoom: CGFloat = 1, offsetX: CGFloat = 0, offsetY: CGFloat = 0) {
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.frame = frame
        self.zoom = zoom
        self.offsetX = offsetX
        self.offsetY = offsetY
    }

    /// Frame points per picture pixel.
    var scale: CGFloat { frame / CGFloat(min(imageWidth, imageHeight)) * zoom }

    /// The same crop after a pinch or a drag, kept within bounds: zoom between 1 and `maxZoom`, and never moved so far that the
    /// frame shows past the picture's edge.
    func moved(zoomBy: CGFloat = 1, dx: CGFloat = 0, dy: CGFloat = 0) -> AvatarCrop {
        var next = self
        next.zoom = min(max(zoom * zoomBy, 1), Self.maxZoom)
        let maxX = max(0, (CGFloat(imageWidth) * next.scale - frame) / 2)
        let maxY = max(0, (CGFloat(imageHeight) * next.scale - frame) / 2)
        next.offsetX = min(max(offsetX + dx, -maxX), maxX)
        next.offsetY = min(max(offsetY + dy, -maxY), maxY)
        return next
    }

    /// The same crop with the zoom set to `value` (the slider), kept within bounds.
    func zoomed(to value: CGFloat) -> AvatarCrop { moved(zoomBy: value / zoom) }

    /// The part of the picture inside the frame, in picture pixels: left, top and side.
    func sourceSquare() -> (left: Int, top: Int, side: Int) {
        let side = frame / scale
        let left = (CGFloat(imageWidth) - side) / 2 - offsetX / scale
        let top = (CGFloat(imageHeight) - side) / 2 - offsetY / scale
        let clamped = min(side, CGFloat(min(imageWidth, imageHeight)))
        // Rounded, not truncated: float arithmetic lands a pixel short (999.99) as often as not.
        return (
            Int(min(max(left, 0), max(0, CGFloat(imageWidth) - clamped)).rounded()),
            Int(min(max(top, 0), max(0, CGFloat(imageHeight) - clamped)).rounded()),
            Int(clamped.rounded())
        )
    }
}
