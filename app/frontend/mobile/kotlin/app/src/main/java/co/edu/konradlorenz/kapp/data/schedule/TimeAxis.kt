package co.edu.konradlorenz.kapp.data.schedule

/**
 * The geometry of a day on a time axis (#313), apart from the screen so it is tested without one.
 *
 * A class is as tall as it is long, so a three-hour class looks three times a one-hour one and a
 * gap shows. The axis runs from the first class of the week to the last, rounded out to whole
 * hours, not over 24 hours. Anything that coincides with a class goes beside it. Everything is in minutes: the
 * screen multiplies by its own scale.
 */
data class TimeAxis(
    /** First and last minute drawn, both on the hour. */
    val startMinute: Int,
    val endMinute: Int,
) {
    val length: Int get() = endMinute - startMinute

    /** The hours to label, from the first to the last. */
    val hours: List<Int> get() = (startMinute..endMinute step 60).map { it / 60 }

    /** Minutes from the top of the axis, or `null` when [minute] is outside it. */
    fun offsetOf(minute: Int): Int? = if (minute in startMinute..endMinute) minute - startMinute else null
}

/**
 * An activity placed on a [TimeAxis]: [top] and [height] in minutes from the axis's start, and the
 * [column] it takes among the [columns] that share its row with whatever coincides with it. SINU
 * never lets two classes cross, so today this only happens to what is not a class (an event, a
 * club meeting) once those exist.
 */
data class Placement(
    val occurrence: ClassOccurrence,
    val top: Int,
    val height: Int,
    val column: Int,
    val columns: Int,
)

/** A class whose two times can be read and that ends after it starts; anything else cannot be placed. */
private fun ClassOccurrence.minutes(): Pair<Int, Int>? {
    val start = minuteOf(startTime) ?: return null
    val end = minuteOf(endTime) ?: return null
    return if (end > start) start to end else null
}

/** The axis that fits every class in [classes], or `null` when none can be placed. */
fun timeAxisOf(classes: List<ClassOccurrence>): TimeAxis? {
    val times = classes.mapNotNull { it.minutes() }
    if (times.isEmpty()) return null
    val first = times.minOf { it.first }
    val last = times.maxOf { it.second }
    return TimeAxis(startMinute = first / 60 * 60, endMinute = (last + 59) / 60 * 60)
}

/** A class with its two times read, and the column it was given. */
private class Timed(val occurrence: ClassOccurrence, val start: Int, val end: Int, var column: Int = 0)

/**
 * Where each of [classes] goes on [axis]. Whatever coincides with another shares its row with it:
 * they split the width, each keeping its own time. A class that cannot be read is left out, never
 * guessed at.
 */
fun placementsOf(classes: List<ClassOccurrence>, axis: TimeAxis): List<Placement> {
    val timed = classes
        .mapNotNull { c -> c.minutes()?.let { (start, end) -> Timed(c, start, end) } }
        .sortedWith(compareBy({ it.start }, { it.end }))

    val result = mutableListOf<Placement>()
    // A cluster is a run of activities each coinciding with the one before it, directly or through another.
    val cluster = mutableListOf<Timed>()
    val columnEnds = mutableListOf<Int>()
    var clusterEnd = Int.MIN_VALUE

    fun flush() {
        val columns = maxOf(columnEnds.size, 1)
        cluster.mapTo(result) {
            Placement(it.occurrence, top = it.start - axis.startMinute, height = it.end - it.start, column = it.column, columns = columns)
        }
        cluster.clear()
        columnEnds.clear()
    }

    for (c in timed) {
        if (c.start >= clusterEnd) flush()
        // The first column that is free by the time this one starts.
        val free = columnEnds.indexOfFirst { it <= c.start }
        c.column = if (free >= 0) free else columnEnds.size
        if (free >= 0) columnEnds[free] = c.end else columnEnds += c.end
        cluster += c
        clusterEnd = if (clusterEnd == Int.MIN_VALUE) c.end else maxOf(clusterEnd, c.end)
    }
    flush()
    return result
}

/**
 * The minute a day opens at: the top of the axis when no class is shown; else the time now when
 * [isToday] and it is inside the axis; else the first class.
 */
fun focusMinute(axis: TimeAxis, classes: List<ClassOccurrence>, isToday: Boolean, nowMinute: Int): Int {
    // Nothing to look at, nothing to scroll to: an empty day opens at the top of the axis.
    val first = classes.mapNotNull { it.minutes()?.first }.minOrNull() ?: return 0
    if (isToday) axis.offsetOf(nowMinute)?.let { return it }
    return (first - axis.startMinute).coerceAtLeast(0)
}

/**
 * Whether the axis fits at this text size. Past [LARGE_TEXT] a row has to grow with its text, and
 * a row as tall as its class cannot: the list takes the axis's place.
 */
fun usesAxis(fontScale: Float): Boolean = fontScale < LARGE_TEXT

const val LARGE_TEXT = 1.3f
