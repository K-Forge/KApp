package co.edu.konradlorenz.kapp.data.schedule

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.TemporalAdjusters

/** The Monday of the week [date] is in: the week the server snaps any date to. */
fun weekStartOf(date: LocalDate): LocalDate = date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

/**
 * The day Horario has open after the date may have changed under it, as Inicio does (#332). A
 * person looking at today when midnight passes is looking at yesterday: the new today opens. Anyone
 * looking at another day stays where they are.
 */
fun dayAfterClock(open: LocalDate, wasToday: LocalDate, isToday: LocalDate): LocalDate =
    if (open == wasToday && isToday != wasToday) isToday else open

/**
 * Whether Hoy has nothing to do: in Mes, the month shown is today's; in the other views, the day
 * open is today.
 */
fun isOnToday(inMonth: Boolean, open: LocalDate, month: YearMonth, today: LocalDate): Boolean =
    if (inMonth) month == YearMonth.from(today) else open == today

/**
 * The day a horizontal swipe opens, as in iOS: one day to either side, across the week's edge, so
 * Sunday swiped forward is the next Monday. In 2 días the pair is Saturday and Sunday from either of
 * them, so one day more would show the same pair: forward goes straight to Monday and back to Friday.
 * [step] is 1 for the next day and -1 for the one before.
 */
fun swipeTarget(twoDays: Boolean, open: LocalDate, step: Int): LocalDate {
    if (!twoDays || open.dayOfWeek.value < 6) return open.plusDays(step.toLong())
    val monday = weekStartOf(open)
    return if (step > 0) monday.plusDays(7) else monday.plusDays(4)
}

/**
 * Which of the week's days (0 is Monday) have no class, for the one line Semana writes instead of
 * seven headings that say nothing. Empty until the week is read: a week not read has no day that is
 * known to be empty.
 */
fun emptyWeekdays(read: Boolean, classesOf: (Int) -> Int): List<Int> =
    if (!read) emptyList() else (0..6).filter { classesOf(it) == 0 }

/** "martes, jueves y domingo": commas, and "y" before the last one. */
fun listInSpanish(items: List<String>): String = when (items.size) {
    0 -> ""
    1 -> items.single()
    else -> items.dropLast(1).joinToString(", ") + " y " + items.last()
}
