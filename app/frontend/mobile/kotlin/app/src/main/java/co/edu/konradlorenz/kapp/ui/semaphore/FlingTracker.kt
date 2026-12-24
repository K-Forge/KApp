package co.edu.konradlorenz.kapp.ui.semaphore

/**
 * The speed a drag leaves the canvas with, for its fling (#311). It follows the centre of the
 * fingers, so a pinch must not feed it: lifting one finger before the other moves that centre from
 * the middle to the finger left, hundreds of pixels in a few milliseconds, which would read as a
 * hard throw. So it forgets what it saw whenever the number of fingers changes.
 *
 * - A gesture that was always one finger throws with the speed of its last stretch, however short:
 *   a flick can be over in 50 ms. Two samples are enough.
 * - A gesture that had more than one finger must then have a full [MIN_SPAN_MS] of one finger
 *   moving, or it was a pinch letting go.
 * - Whoever stops before letting go does not throw: a finger that rests sends no events, so the
 *   lift is timed, and a last sample older than [STALE_MS] is a pause, not a speed.
 */
class FlingTracker {
    private class Sample(val timeMs: Long, val x: Float, val y: Float)

    private val samples = ArrayList<Sample>()
    private var fingers = 0
    private var wasPinch = false

    /** The fingers down at [timeMs], as (x, y) pairs. */
    fun add(timeMs: Long, positions: List<Pair<Float, Float>>) {
        // The last finger lifting is not a sample: [finish] is told when it happened.
        if (positions.isEmpty()) return
        if (positions.size != fingers) {
            samples.clear()
            fingers = positions.size
        }
        if (positions.size > 1) wasPinch = true
        samples.add(
            Sample(
                timeMs,
                positions.sumOf { it.first.toDouble() }.toFloat() / positions.size,
                positions.sumOf { it.second.toDouble() }.toFloat() / positions.size,
            ),
        )
        while (samples.size > 1 && timeMs - samples.first().timeMs > WINDOW_MS) samples.removeAt(0)
    }

    /** Pixels per second as (x, y) for a lift at [timeMs], or `null` when nothing should be thrown. */
    fun velocity(timeMs: Long): Pair<Float, Float>? {
        if (fingers != 1 || samples.size < 2) return null
        val first = samples.first()
        val last = samples.last()
        if (timeMs - last.timeMs > STALE_MS) return null
        val span = last.timeMs - first.timeMs
        if (span <= 0 || (wasPinch && span < MIN_SPAN_MS)) return null
        return (last.x - first.x) * 1000f / span to (last.y - first.y) * 1000f / span
    }

    /** The gesture is over, the last finger lifting at [timeMs]: what [velocity] says, and a clean start. */
    fun finish(timeMs: Long): Pair<Float, Float>? =
        velocity(timeMs).also { samples.clear(); fingers = 0; wasPinch = false }

    companion object {
        /** How much of the end of the drag the speed is read from. */
        const val WINDOW_MS = 120L

        /** After a pinch, less than this with one finger is a pinch letting go, not a throw. */
        const val MIN_SPAN_MS = 80L

        /** A last sample older than this at the lift means the finger had stopped. */
        const val STALE_MS = 40L
    }
}
