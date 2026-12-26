import CoreGraphics

/// When the bottom bar folds into a circle and when it opens again. Mirrors `BarShrink.kt`.
///
/// Fed with how far the content moved (`scrolled`: positive when it went up, which is the finger going up, the way to
/// read further down). Going down for `collapseAfter` points folds the bar; going back up for `expandAfter` opens it,
/// which is shorter on purpose: it is easier to want the bar back than to want it gone. A change of direction starts
/// the count again, so a jitter folds nothing, and the top of the content always opens it.
///
/// With `enabled` false (VoiceOver, Switch Control) it never folds: the bar a person cannot see is the bar they
/// cannot find.
struct BarShrink: Equatable {
    var collapseAfter: CGFloat = 16
    var expandAfter: CGFloat = 8
    var enabled = true
    private(set) var collapsed = false
    private var travelled: CGFloat = 0

    /// The content moved by `dy` (positive: up). `atTop` says it is at its first row.
    mutating func scrolled(_ dy: CGFloat, atTop: Bool = false) {
        guard enabled, !atTop else {
            open()
            return
        }
        if dy == 0 { return }
        // Another direction: what was counted does not carry over.
        if travelled != 0 && (travelled > 0) != (dy > 0) { travelled = 0 }
        travelled += dy
        if travelled >= collapseAfter { collapsed = true }
        if -travelled >= expandAfter { collapsed = false }
    }

    /// A tap on the circle, or a change of tab: open and forget what was counted.
    mutating func open() {
        collapsed = false
        travelled = 0
    }
}
