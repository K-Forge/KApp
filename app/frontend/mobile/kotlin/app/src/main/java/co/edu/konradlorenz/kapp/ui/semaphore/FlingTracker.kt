package co.edu.konradlorenz.kapp.ui.semaphore

/**
 * The speed a drag leaves the canvas with, for its fling (#311). It follows the centre of the
 * fingers, so a pinch must not feed it: lifting one finger before the other moves that centre from
 * the middle to the finger left, hundreds of pixels in a few milliseconds, which would read as a
 * hard throw. So it forgets what it saw whenever the number of fingers changes, and a gesture
 * only flings if its last stretch was one finger moving for at least [MIN_SPAN_MS].
 */
class FlingTracker {
    private class Sample(val timeMs: Long, val x: Float, val y: Float)

    private val samples = ArrayList<Sample>()
    private var fingers = 0

    /** The fingers down at [timeMs], as (x, y) pairs. */
    fun add(timeMs: Long, positions: List<Pair<Float, Float>>) {
        // The last finger lifting is not a sample: what came before it is what [finish] reads.
        if (positions.isEmpty()) return
        if (positions.size != fingers) {
            samples.clear()
            fingers = positions.size
        }
        samples.add(Sample(timeMs, positions.sumOf { it.first.toDouble() }.toFloat() / positions.size, positions.sumOf { it.second.toDouble() }.toFloat() / positions.size))
        while (samples.size > 1 && timeMs - samples.first().timeMs > WINDOW_MS) samples.removeAt(0)
    }

    /** Pixels per second as (x, y), or `null` when the gesture ended as a pinch or without moving. */
    fun velocity(): Pair<Float, Float>? {
        if (fingers != 1 || samples.size < 2) return null
        val first = samples.first()
        val last = samples.last()
        val span = last.timeMs - first.timeMs
        if (span < MIN_SPAN_MS) return null
        return (last.x - first.x) * 1000f / span to (last.y - first.y) * 1000f / span
    }

    /** The gesture is over: what [velocity] would say now, and nothing after. */
    fun finish(): Pair<Float, Float>? = velocity().also { samples.clear(); fingers = 0 }

    companion object {
        /** How much of the end of the drag the speed is read from. */
        const val WINDOW_MS = 120L

        /** Less than this with one finger is a pinch letting go, not a throw. */
        const val MIN_SPAN_MS = 80L
    }
}
