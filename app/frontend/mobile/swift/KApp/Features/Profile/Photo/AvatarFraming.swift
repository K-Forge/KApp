import CoreGraphics

/// The framing in Ajustar while two fingers may be at work at once: the drag and the pinch end one after the other, and neither may
/// be settled (cut to what the picture allows) with the other still counting for nothing.
///
/// `crop` is the framing as of the last time no gesture was left running. What a gesture that ended while the other went on did is
/// held **uncut** in `heldDrag` and `heldZoom` until the last one ends; `live` is always the crop plus what is held plus what the
/// running gestures say, so a gesture that ends never makes the photo jump.
struct AvatarFraming: Equatable {
    private(set) var crop: AvatarCrop
    private(set) var heldDrag = CGSize.zero
    private(set) var heldZoom: CGFloat = 1

    init(_ crop: AvatarCrop) { self.crop = crop }

    /// What is on screen: with the gestures in progress, if any.
    func live(drag: CGSize = .zero, zoom: CGFloat = 1) -> AvatarCrop {
        crop.moved(zoomBy: heldZoom * zoom, dx: heldDrag.width + drag.width, dy: heldDrag.height + drag.height)
    }

    /// The drag ended with `translation`. `pinchRunning` says whether the pinch is still going on, with `zoom` as it stands.
    mutating func dragEnded(_ translation: CGSize, pinchRunning: Bool, zoom: CGFloat = 1) {
        if pinchRunning {
            heldDrag = CGSize(width: heldDrag.width + translation.width, height: heldDrag.height + translation.height)
        } else {
            settle(drag: translation, zoom: 1)
        }
    }

    /// The pinch ended with `magnification`. `dragRunning` says whether the drag is still going on.
    mutating func pinchEnded(_ magnification: CGFloat, dragRunning: Bool) {
        if dragRunning {
            heldZoom *= magnification
        } else {
            settle(drag: .zero, zoom: magnification)
        }
    }

    /// The slider, the VoiceOver actions: a whole new framing, with nothing held.
    mutating func replace(with crop: AvatarCrop) {
        self.crop = crop
        heldDrag = .zero
        heldZoom = 1
    }

    private mutating func settle(drag: CGSize, zoom: CGFloat) {
        replace(with: live(drag: drag, zoom: zoom))
    }
}
