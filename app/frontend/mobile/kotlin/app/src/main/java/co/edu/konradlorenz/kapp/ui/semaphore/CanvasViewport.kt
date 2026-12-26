package co.edu.konradlorenz.kapp.ui.semaphore

import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

/**
 * Where the semáforo canvas sits in its view (#311). The canvas is laid out once, in dp at zoom 1;
 * moving and zooming only change these three numbers, which the screen applies to one layer, so
 * nothing is measured again on a frame. A content point `(x, y)` in dp is at
 * `(x * density * zoom + offsetX, y * density * zoom + offsetY)` in pixels.
 */
data class CanvasViewport(val zoom: Float, val offsetX: Float, val offsetY: Float) {

    /** The view the canvas is shown in, and the canvas itself. All in pixels except [contentWidth], [contentHeight]. */
    data class Frame(
        val viewWidth: Float,
        val viewHeight: Float,
        /** The canvas in dp at zoom 1. */
        val contentWidth: Float,
        val contentHeight: Float,
        val density: Float,
        /** What the fixed headings and the floating controls take at the top, in pixels. */
        val topInset: Float,
        /** And at the bottom. */
        val bottomInset: Float,
    ) {
        /** The zoom that shows the whole canvas, which is also as far out as it goes. */
        val fitZoom: Float
            get() = min(
                viewWidth / ((contentWidth + FIT_MARGIN) * density),
                (viewHeight - topInset - bottomInset).coerceAtLeast(1f) / (contentHeight.coerceAtLeast(1f) * density),
            )
        val minZoom: Float get() = min(fitZoom * 0.9f, READABLE_ZOOM)
        val maxZoom: Float get() = MAX_ZOOM
    }

    fun screenX(frame: Frame, x: Float) = x * frame.density * zoom + offsetX
    fun screenY(frame: Frame, y: Float) = y * frame.density * zoom + offsetY

    /** The content point (dp) under the screen point ([x], [y]). */
    fun contentX(frame: Frame, x: Float) = (x - offsetX) / (frame.density * zoom)
    fun contentY(frame: Frame, y: Float) = (y - offsetY) / (frame.density * zoom)

    /**
     * Kept where the canvas cannot be lost: a quarter of the view at most is empty on any side, so
     * a drag or a fling that goes too far stops at an edge instead of leaving a blank screen. At
     * a zoom where all of it fits, it can still be moved a little, but never out of sight.
     * Vertically it can also always go as far as the headings and the controls need: the first
     * row can sit under the headings, and the last one above the controls, even on a short view
     * where a quarter of it is less than they take.
     */
    fun clamped(frame: Frame): CanvasViewport {
        val scale = frame.density * zoom
        val w = frame.contentWidth * scale
        val h = frame.contentHeight * scale
        val maxX = frame.viewWidth * EDGE_SLACK
        val maxY = maxOf(frame.viewHeight * EDGE_SLACK, frame.topInset)
        val endY = minOf(frame.viewHeight * (1 - EDGE_SLACK), frame.viewHeight - frame.bottomInset)
        return copy(
            offsetX = offsetX.coerceIn(minOf(frame.viewWidth * (1 - EDGE_SLACK) - w, 0f), maxX),
            offsetY = offsetY.coerceIn(minOf(endY - h, 0f), maxY),
        )
    }

    fun panned(frame: Frame, dx: Float, dy: Float) = copy(offsetX = offsetX + dx, offsetY = offsetY + dy).clamped(frame)

    /** Zoomed by [factor] around the screen point ([px], [py]), which stays under the fingers. */
    fun zoomed(frame: Frame, factor: Float, px: Float, py: Float): CanvasViewport {
        val next = (zoom * factor).coerceIn(frame.minZoom, frame.maxZoom)
        val applied = next / zoom
        return CanvasViewport(next, px - (px - offsetX) * applied, py - (py - offsetY) * applied).clamped(frame)
    }

    /**
     * Moved, if it has to be, so [box] is seen in what the headings above and the card below
     * ([bottomReserve] pixels from the bottom) leave free: centred in it when it was behind
     * either, or beyond a side. Left alone when it is already in plain sight.
     */
    fun revealed(frame: Frame, box: CanvasBox, bottomReserve: Float): CanvasViewport {
        val half = box.height * frame.density * zoom / 2f
        val cx = screenX(frame, box.centreX)
        val cy = screenY(frame, box.centreY)
        val top = frame.topInset
        val bottom = frame.viewHeight - bottomReserve
        val dy = if (cy - half < top || cy + half > bottom) (top + bottom) / 2f - cy else 0f
        val reachX = box.width * frame.density * zoom / 2f
        val dx = if (cx - reachX < 0f || cx + reachX > frame.viewWidth) frame.viewWidth / 2f - cx else 0f
        return if (dx == 0f && dy == 0f) this else panned(frame, dx, dy)
    }

    /** What to keep to come back to this place at another size of view: the point at its centre. */
    fun memory(frame: Frame) = CanvasMemory(zoom, contentX(frame, frame.viewWidth / 2f), contentY(frame, frame.viewHeight / 2f))

    /** Far out, a box is only its colour: names and credits do not fit. */
    fun isFar(): Boolean = zoom < FAR_ZOOM

    /** Out far enough that tapping again goes back in, rather than out. */
    fun isOverview(frame: Frame): Boolean = zoom < READABLE_ZOOM * 0.75f && zoom <= frame.fitZoom * 1.25f

    /** A double tap at ([x], [y]): in by [DOUBLE_TAP_ZOOM], or back out to the whole canvas once close enough. */
    fun doubleTapped(frame: Frame, x: Float, y: Float): CanvasViewport =
        if (zoom >= frame.maxZoom * 0.9f) fitAll(frame) else zoomed(frame, DOUBLE_TAP_ZOOM, x, y)

    companion object {
        const val MAX_ZOOM = 1.8f

        /** How much of the view may be empty beside the canvas, as a share of it. */
        const val EDGE_SLACK = 0.25f

        /** The size the prototype opens at: names are readable. */
        const val READABLE_ZOOM = 0.9f
        const val FAR_ZOOM = 0.5f
        const val DOUBLE_TAP_ZOOM = 1.6f
        const val BUTTON_ZOOM = 1.35f

        /** dp of air around the canvas when it is fitted. */
        private const val FIT_MARGIN = 10f

        /**
         * The place [memory] kept, in a view that may have another size (the phone turned, or the
         * student came back from another tab): the same point at the centre, at the same zoom.
         */
        fun restore(frame: Frame, memory: CanvasMemory): CanvasViewport {
            val zoom = memory.zoom.coerceIn(frame.minZoom, frame.maxZoom)
            val scale = frame.density * zoom
            return CanvasViewport(
                zoom,
                frame.viewWidth / 2f - memory.centreX * scale,
                frame.viewHeight / 2f - memory.centreY * scale,
            ).clamped(frame)
        }

        /** **Todo**: the whole canvas, centred under the headings. */
        fun fitAll(frame: Frame): CanvasViewport {
            val zoom = frame.fitZoom.coerceIn(frame.minZoom, frame.maxZoom)
            val width = frame.contentWidth * frame.density * zoom
            return CanvasViewport(zoom, (frame.viewWidth - width) / 2f, frame.topInset).clamped(frame)
        }

        /**
         * Opens on [column] (a pensum level, 1-based, whose left edge is [columnLeft] dp and width
         * [columnWidth]) at a readable size, centred sideways, just under the headings.
         */
        fun opening(frame: Frame, columnLeft: Float, columnWidth: Float): CanvasViewport {
            val zoom = READABLE_ZOOM.coerceIn(frame.minZoom, frame.maxZoom)
            val centre = (columnLeft + columnWidth / 2f) * frame.density * zoom
            return CanvasViewport(zoom, frame.viewWidth / 2f - centre, frame.topInset).clamped(frame)
        }
    }
}

/** Where the student was on the canvas: the zoom, and the point (dp) under the centre of the view. */
data class CanvasMemory(val zoom: Float, val centreX: Float, val centreY: Float)

/** A course's box on the canvas, in dp at zoom 1, for finding what a finger touched. */
data class CanvasBox(val code: String, val left: Float, val top: Float, val width: Float, val height: Float) {
    val centreX: Float get() = left + width / 2
    val centreY: Float get() = top + height / 2
}

/**
 * The box a tap at the screen point ([x], [y]) means. A box drawn smaller than [minTouch] pixels
 * across is still [minTouch] wide to a finger, so a tap on a far-out canvas selects the nearest
 * course instead of missing; where two reach the same point, the nearer centre wins. Nothing
 * within reach is `null`.
 */
fun CanvasViewport.boxAt(frame: CanvasViewport.Frame, boxes: List<CanvasBox>, x: Float, y: Float, minTouch: Float): CanvasBox? {
    val cx = contentX(frame, x)
    val cy = contentY(frame, y)
    val scale = frame.density * zoom
    val reachX = max(minTouch / scale, 0f) / 2f
    val reachY = reachX
    return boxes
        .filter { abs(cx - it.centreX) <= max(it.width / 2f, reachX) && abs(cy - it.centreY) <= max(it.height / 2f, reachY) }
        .minByOrNull { hypot((cx - it.centreX) / it.width, (cy - it.centreY) / it.height) }
}

private fun abs(v: Float) = if (v < 0) -v else v
