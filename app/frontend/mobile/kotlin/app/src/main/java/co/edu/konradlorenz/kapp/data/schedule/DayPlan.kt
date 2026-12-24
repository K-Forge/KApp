package co.edu.konradlorenz.kapp.data.schedule

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime

/** Where a class of today stands at a given moment. */
enum class ClassStatus { Finished, Current, Upcoming }

/** One line of "Tu día": a class, or the free time between two. */
sealed interface DayItem {
    data class Lesson(val occurrence: ClassOccurrence, val status: ClassStatus) : DayItem

    /** Free time between two classes, in minutes. */
    data class Gap(val minutes: Int) : DayItem
}

/** What the card at the top of Inicio says. */
sealed interface DayFocus {
    /** The timetable was read and has nothing today. Never used for a timetable that was not read. */
    data object NoClasses : DayFocus

    /** Every class of the day is over. */
    data object AllDone : DayFocus

    data class Upcoming(val occurrence: ClassOccurrence, val startsInMinutes: Int) : DayFocus

    /** In progress; of two overlapping classes, the one that starts first. */
    data class Current(val occurrence: ClassOccurrence) : DayFocus
}

/**
 * A day's classes as Inicio shows them: what is next, what is over, and the gaps in between.
 *
 * Pure arithmetic over the timetable and the time of day, so it is tested without a screen. It
 * never invents a class: everything comes from [classes], and a class that cannot be placed in time
 * is left out rather than guessed at.
 */
data class DayPlan(val items: List<DayItem>, val focus: DayFocus)

fun dayPlan(classes: List<ClassOccurrence>, now: LocalTime): DayPlan {
    val ordered = classes
        .mapNotNull { c ->
            val start = minuteOf(c.startTime) ?: return@mapNotNull null
            val end = minuteOf(c.endTime) ?: return@mapNotNull null
            Triple(c, start, end)
        }
        .sortedWith(compareBy({ it.second }, { it.third }))
    val minute = now.hour * 60 + now.minute

    val items = mutableListOf<DayItem>()
    var coveredUntil: Int? = null
    var current: ClassOccurrence? = null
    var next: Pair<ClassOccurrence, Int>? = null
    for ((occurrence, start, end) in ordered) {
        // Overlapping classes leave no gap: free time starts after the latest end so far.
        coveredUntil?.let { if (start > it) items += DayItem.Gap(start - it) }
        coveredUntil = maxOf(coveredUntil ?: end, end)
        val status = when {
            minute >= end -> ClassStatus.Finished
            minute >= start -> ClassStatus.Current.also { if (current == null) current = occurrence }
            else -> ClassStatus.Upcoming.also { if (next == null) next = occurrence to (start - minute) }
        }
        items += DayItem.Lesson(occurrence, status)
    }
    val focus = current?.let { DayFocus.Current(it) }
        ?: next?.let { DayFocus.Upcoming(it.first, it.second) }
        ?: if (ordered.isEmpty()) DayFocus.NoClasses else DayFocus.AllDone
    return DayPlan(items, focus)
}

/** `"18:15"` as minutes after midnight, or `null` when it is not a time. */
fun minuteOf(time: String): Int? {
    val parts = time.split(":").mapNotNull { it.toIntOrNull() }
    if (parts.size != 2 || parts[0] !in 0..23 || parts[1] !in 0..59) return null
    return parts[0] * 60 + parts[1]
}

/** The first day after [today] with classes: Inicio's "Mañana", or the next day there is. */
data class UpcomingDay(val date: LocalDate, val classes: List<ClassOccurrence>)

/**
 * The next day after [today] with classes, looking in [thisWeek] and then in [nextWeek]. `null`
 * when neither has one. [nextWeek] may be `null` only when this week still has one: the caller
 * does not ask for the next week otherwise, and says nothing if it could not be read.
 */
fun upcomingDay(today: LocalDate, thisWeek: WeekAgenda, nextWeek: WeekAgenda?): UpcomingDay? =
    sequenceOf(thisWeek, nextWeek).filterNotNull().firstNotNullOfOrNull { week ->
        val monday = LocalDate.parse(week.weekStart)
        DayOfWeek.entries.firstNotNullOfOrNull { day ->
            val date = monday.plusDays(day.ordinal.toLong())
            val classes = week.days[day.name].orEmpty()
            if (date.isAfter(today) && classes.isNotEmpty()) UpcomingDay(date, classes) else null
        }
    }

/** "40 minutos", "1 hora", "1 hora y 15 minutos", "2 horas": the words of Inicio, as iOS says them. */
fun durationWords(minutes: Int): String {
    val hours = minutes / 60
    val rest = minutes % 60
    fun unit(n: Int, one: String, many: String) = if (n == 1) "1 $one" else "$n $many"
    return when {
        hours == 0 -> unit(rest, "minuto", "minutos")
        rest == 0 -> unit(hours, "hora", "horas")
        else -> "${unit(hours, "hora", "horas")} y ${unit(rest, "minuto", "minutos")}"
    }
}
