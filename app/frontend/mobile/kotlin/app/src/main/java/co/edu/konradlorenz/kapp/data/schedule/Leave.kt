package co.edu.konradlorenz.kapp.data.schedule

import co.edu.konradlorenz.kapp.data.map.DirectionsLoader
import co.edu.konradlorenz.kapp.data.map.DirectionsOutcome

/**
 * When to leave for a class (#301). The map's `walk` is from one building to the other, straight line
 * between their nearest corners: it does not count leaving the room, going up or reaching the door, and
 * nothing here invents minutes for that. So the time is a limit, "leave before", never an arrival time.
 * Said only when the class before it that day is in another building
 * and the map gave the walk between the two. Every number is an estimate, and every other case says
 * nothing: no previous class, the same building, a class with no room or building, a map with no
 * `walk`.
 */
sealed interface LeaveAdvice {
    /** Leave before [minute] (after midnight): the class's start minus the building-to-building walk of [walkMinutes], an estimate that stops at the building. */
    data class At(val minute: Int, val walkMinutes: Int) : LeaveAdvice

    /** The walk between the buildings alone takes longer than the [gapMinutes] between the two classes: there is surely no time. */
    data class NotEnoughTime(val gapMinutes: Int, val walkMinutes: Int) : LeaveAdvice
}

/**
 * The class right before [target] that day, when it is in another building: both buildings known and
 * different, and no more than [MAX_GAP_MINUTES] apart. SINU never lets two classes cross, so the one before is the latest to start earlier; a
 * class with no building says nothing, because "another building" is not known.
 */
fun previousInOtherBuilding(classes: List<ClassOccurrence>, target: ClassOccurrence): ClassOccurrence? {
    val start = minuteOf(target.startTime) ?: return null
    val targetBuilding = target.buildingCode ?: return null
    val previous = classes
        .filter { (minuteOf(it.startTime) ?: Int.MAX_VALUE) < start }
        .maxByOrNull { minuteOf(it.startTime) ?: Int.MIN_VALUE } ?: return null
    val before = previous.buildingCode ?: return null
    if (before == targetBuilding) return null
    // Beyond this gap nobody knows where the person is: they have not stayed at the building of the class before.
    val end = minuteOf(previous.endTime) ?: return null
    return previous.takeIf { start - end <= MAX_GAP_MINUTES }
}

/** The longest wait between two classes for which the class before still says where the person comes from. */
const val MAX_GAP_MINUTES = 90

/** What to say for the walk of [walkMinutes] from [previous] to [target], at [nowMinute]; `null` when nothing useful is left to say. */
fun leaveAdvice(previous: ClassOccurrence, target: ClassOccurrence, walkMinutes: Int, nowMinute: Int): LeaveAdvice? {
    val start = minuteOf(target.startTime) ?: return null
    val end = minuteOf(previous.endTime) ?: return null
    val gap = start - end
    if (walkMinutes > gap) return LeaveAdvice.NotEnoughTime(gap, walkMinutes)
    val leaveAt = start - walkMinutes
    // Already past: "Sal antes de las 9:50" at 9:55 is no help, and the card says how long is left.
    return if (nowMinute >= leaveAt) null else LeaveAdvice.At(leaveAt, walkMinutes)
}

/** The sentence for [advice]: an estimate, and it says what the walk covers. */
fun leaveText(advice: LeaveAdvice): String = when (advice) {
    is LeaveAdvice.At ->
        "Sal antes de las ${advice.minute / 60}:${"%02d".format(advice.minute % 60)}: son unos ${advice.walkMinutes} min a pie hasta el edificio, sin contar el trayecto adentro."
    is LeaveAdvice.NotEnoughTime ->
        "Entre las dos clases hay ${advice.gapMinutes} min y solo caminar hasta el otro edificio toma unos ${advice.walkMinutes} min: es probable que llegues tarde."
}

/**
 * The map's walk from [previous]'s building to [target]'s building, in minutes; `null` when [target] has no
 * room or building, or the map does not answer or gives no `walk` (a building without a footprint).
 */
suspend fun walkMinutes(directions: DirectionsLoader, previous: ClassOccurrence, target: ClassOccurrence): Int? {
    val room = target.room ?: return null
    val building = target.buildingCode ?: return null
    val from = previous.buildingCode ?: return null
    return ((directions.load(room, building, fromBuilding = from)) as? DirectionsOutcome.Found)?.directions?.walk?.minutes
}

/** A class right after one in another building, with less time between them than the walk takes: Horario's warning. */
data class WalkWarning(val target: ClassOccurrence, val advice: LeaveAdvice.NotEnoughTime)

/** What identifies a walk across days: the same two buildings and room give the same one on Monday and on Friday. */
fun walkKey(previous: ClassOccurrence, target: ClassOccurrence): String? {
    val from = previous.buildingCode ?: return null
    val building = target.buildingCode ?: return null
    val room = target.room ?: return null
    return "$from>$building/$room"
}

/**
 * The warnings of one day's [classes], given the walks the map has answered ([walks] by [walkKey]). A walk
 * longer than the gap means surely no time; a longer gap says nothing, because the walk stops at the
 * building and nobody knows the way inside. No walk read, no warning. With [nowMinute] (the day is today),
 * a class that already started gets none.
 */
fun walkWarnings(classes: List<ClassOccurrence>, walks: Map<String, Int>, nowMinute: Int? = null): List<WalkWarning> =
    classes.sortedBy { minuteOf(it.startTime) ?: Int.MAX_VALUE }.mapNotNull { target ->
        // Today, a class that already started has nothing left to warn about.
        if (nowMinute != null && (minuteOf(target.startTime) ?: Int.MAX_VALUE) <= nowMinute) return@mapNotNull null
        val previous = previousInOtherBuilding(classes, target) ?: return@mapNotNull null
        val walk = walkKey(previous, target)?.let { walks[it] } ?: return@mapNotNull null
        (leaveAdvice(previous, target, walk, nowMinute = -1) as? LeaveAdvice.NotEnoughTime)?.let { WalkWarning(target, it) }
    }
