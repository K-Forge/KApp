package co.edu.konradlorenz.kapp.ui.navigation

import co.edu.konradlorenz.kapp.data.schedule.ClassRef
import co.edu.konradlorenz.kapp.data.schedule.DayItem
import co.edu.konradlorenz.kapp.data.schedule.dayPlan
import co.edu.konradlorenz.kapp.data.schedule.DayFocus
import co.edu.konradlorenz.kapp.data.schedule.ref
import co.edu.konradlorenz.kapp.ui.home.DayState
import java.time.LocalDate
import java.time.LocalTime

/**
 * What the capsule beside the folded bar offers.
 *
 * Only what has already been read: a timetable that could not be read, is still loading or does not
 * exist says nothing about classes, so it offers [FindRoom] and never a class that may be wrong.
 */
sealed interface BarContext {

    /** The class next or under way: its name, how long until it starts, and where. "Cómo llegar" opens its [ref]. */
    data class Lesson(
        val course: String,
        val room: String?,
        /** The map's name for the room, when it has one (`Sala de cómputo 1` for a SINU code). */
        val roomName: String?,
        /** Minutes until it starts, or `null` while it is under way. */
        val startsInMinutes: Int?,
        val ref: ClassRef,
    ) : BarContext

    /** No class to point at: the way to look for a room. */
    data object FindRoom : BarContext
}

/** The day Inicio read, with the date it was read for: a day kept across midnight is not today's. */
data class BarDay(val date: LocalDate, val state: DayState)

/**
 * The context for [barDay] at [today] and [now], or `null` when the role has no map ([hasMap] false):
 * the capsule leads to the map or to a way there, so without one there is nothing to offer.
 * A day read for another date offers a room, never yesterday's classes as if they were today's.
 */
fun barContext(barDay: BarDay?, today: LocalDate, now: LocalTime, hasMap: Boolean): BarContext? {
    if (!hasMap) return null
    val day = barDay?.takeIf { it.date == today }?.state
    if (day !is DayState.Classes) return BarContext.FindRoom
    // The minutes are worked out again at [now]: the plan was made when the day was read.
    val lessons = day.plan.items.filterIsInstance<DayItem.Lesson>().map { it.occurrence }
    return when (val focus = dayPlan(lessons, now).focus) {
        is DayFocus.Current -> BarContext.Lesson(focus.occurrence.courseName, focus.occurrence.room, day.roomName(focus.occurrence), null, focus.occurrence.ref())
        is DayFocus.Upcoming -> BarContext.Lesson(
            focus.occurrence.courseName,
            focus.occurrence.room,
            day.roomName(focus.occurrence),
            focus.startsInMinutes,
            focus.occurrence.ref(),
        )
        DayFocus.AllDone, DayFocus.NoClasses -> BarContext.FindRoom
    }
}

private fun DayState.Classes.roomName(occurrence: co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence): String? =
    co.edu.konradlorenz.kapp.ui.schedule.roomKey(occurrence)?.let { roomNames[it] }
