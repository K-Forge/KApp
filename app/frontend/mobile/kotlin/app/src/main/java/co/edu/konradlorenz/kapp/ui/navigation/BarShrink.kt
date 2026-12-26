package co.edu.konradlorenz.kapp.ui.navigation

/**
 * When the bottom bar folds into a circle and when it opens again.
 *
 * Fed with how far the content moved ([scrolled]: positive when it went up, which is the finger
 * going up, the way to read further down). Going down for [collapseAfter] pixels folds the bar; going
 * back up for [expandAfter] opens it, which is shorter on purpose: it is easier to want the bar back
 * than to want it gone. A change of direction starts the count again, so a jitter folds nothing, and
 * the top of the content always opens it.
 *
 * With [enabled] false (TalkBack, or anything that explores by touch) it never folds: the bar a
 * person cannot see is the bar they cannot find.
 */
class BarShrink(
    private val collapseAfter: Float,
    private val expandAfter: Float,
    var enabled: Boolean = true,
) {
    var collapsed: Boolean = false
        private set

    private var travelled = 0f

    /** The content moved by [dy] (positive: up). [atTop] says it is at its first row. */
    fun scrolled(dy: Float, atTop: Boolean = false) {
        if (!enabled) {
            open()
            return
        }
        if (atTop) {
            open()
            return
        }
        if (dy == 0f) return
        // Another direction: what was counted does not carry over.
        if (travelled != 0f && (travelled > 0f) != (dy > 0f)) travelled = 0f
        travelled += dy
        if (travelled >= collapseAfter) collapsed = true
        if (-travelled >= expandAfter) collapsed = false
    }

    /** A tap on the circle, or a change of tab: open and forget what was counted. */
    fun open() {
        collapsed = false
        travelled = 0f
    }
}
