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
