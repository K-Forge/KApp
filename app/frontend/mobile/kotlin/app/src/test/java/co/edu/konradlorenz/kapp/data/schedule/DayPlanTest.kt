package co.edu.konradlorenz.kapp.data.schedule

import co.edu.konradlorenz.kapp.ui.home.UpcomingState
import co.edu.konradlorenz.kapp.ui.home.upcomingStateOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalTime

/** Inicio's "Tu día": before, during, between and after classes, overlaps and midnight. */
class DayPlanTest {

    private fun occurrence(start: String, end: String, name: String = "TIC") = ClassOccurrence(
        sectionCode = "S$start",
        sinuCode = "59035",
        pensumItemCode = null,
        courseName = name,
        group = "51",
        professor = "",
        startTime = start,
        endTime = end,
        blocks = 2,
        sede = "Sede Principal",
        buildingCode = "EC",
        room = "405",
        color = "#539392",
    )

    private val day = listOf(
        occurrence("18:15", "20:30"),
        occurrence("07:00", "09:15"),
        occurrence("10:00", "12:15"),
    )

    private fun statuses(plan: DayPlan) =
        plan.items.filterIsInstance<DayItem.Lesson>().map { it.status }

    private fun gaps(plan: DayPlan) = plan.items.filterIsInstance<DayItem.Gap>().map { it.minutes }

    @Test
    fun `before the first class the next one says how long is left`() {
        val plan = dayPlan(day, LocalTime.of(6, 20))
        assertEquals(40, (plan.focus as DayFocus.Upcoming).startsInMinutes)
        assertEquals("07:00", (plan.focus as DayFocus.Upcoming).occurrence.startTime)
        assertEquals(List(3) { ClassStatus.Upcoming }, statuses(plan))
    }

    @Test
    fun `during a class it is the current one and the earlier ones are finished`() {
        val plan = dayPlan(day, LocalTime.of(10, 30))
        assertEquals("10:00", (plan.focus as DayFocus.Current).occurrence.startTime)
        assertEquals(listOf(ClassStatus.Finished, ClassStatus.Current, ClassStatus.Upcoming), statuses(plan))
    }

    @Test
    fun `between classes the focus is the next one and the gap is listed`() {
        val plan = dayPlan(day, LocalTime.of(9, 30))
        assertEquals(30, (plan.focus as DayFocus.Upcoming).startsInMinutes)
        // 09:15 → 10:00 is 45 minutes, 12:15 → 18:15 is six hours.
        assertEquals(listOf(45, 360), gaps(plan))
        assertEquals(
            listOf(true, false, true, false, true),
            plan.items.map { it is DayItem.Lesson },
        )
    }

    @Test
    fun `after the last class everything is finished and the day is done`() {
        val plan = dayPlan(day, LocalTime.of(21, 0))
        assertEquals(DayFocus.AllDone, plan.focus)
        assertEquals(List(3) { ClassStatus.Finished }, statuses(plan))
    }

    @Test
    fun `a class ending this minute is finished and one starting this minute is current`() {
        assertEquals(ClassStatus.Finished, statuses(dayPlan(day, LocalTime.of(9, 15))).first())
        assertEquals(ClassStatus.Current, statuses(dayPlan(day, LocalTime.of(7, 0))).first())
    }

    @Test
    fun `an empty day says there are no classes, not that they are over`() {
        val plan = dayPlan(emptyList(), LocalTime.of(12, 0))
        assertEquals(DayFocus.NoClasses, plan.focus)
        assertTrue(plan.items.isEmpty())
    }

    @Test
    fun `overlapping classes leave no gap and both are listed`() {
        val overlapping = listOf(
            occurrence("08:00", "10:00", "A"),
            occurrence("09:00", "09:30", "B"),
            occurrence("10:30", "11:00", "C"),
        )
        val plan = dayPlan(overlapping, LocalTime.of(9, 10))
        // B ends before A does: free time starts after A, at 10:00, not at 09:30.
        assertEquals(listOf(30), gaps(plan))
        assertEquals("A", (plan.focus as DayFocus.Current).occurrence.courseName)
        assertEquals(listOf(ClassStatus.Current, ClassStatus.Current, ClassStatus.Upcoming), statuses(plan))
    }

    @Test
    fun `just after midnight the day has not started and the first class is far off`() {
        val plan = dayPlan(day, LocalTime.of(0, 0))
        assertEquals(420, (plan.focus as DayFocus.Upcoming).startsInMinutes)
        val late = dayPlan(day, LocalTime.of(23, 59))
        assertEquals(DayFocus.AllDone, late.focus)
    }

    @Test
    fun `a class whose time cannot be read is left out, not guessed`() {
        val plan = dayPlan(listOf(occurrence("tarde", "20:30"), occurrence("07:00", "09:15")), LocalTime.of(8, 0))
        assertEquals(1, plan.items.size)
    }

    @Test
    fun `durations read as words`() {
        assertEquals("1 minuto", durationWords(1))
        assertEquals("40 minutos", durationWords(40))
        assertEquals("1 hora", durationWords(60))
        assertEquals("1 hora y 15 minutos", durationWords(75))
        assertEquals("2 horas", durationWords(120))
        assertEquals("2 horas y 1 minuto", durationWords(121))
    }

    // 2026-12-21 is a Monday.
    private fun week(start: String, vararg days: Pair<String, List<ClassOccurrence>>) = WeekAgenda(
        weekStart = start,
        weekEnd = LocalDate.parse(start).plusDays(6).toString(),
        days = listOf("MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY")
            .associateWith { emptyList<ClassOccurrence>() } + days.toMap(),
    )

    @Test
    fun `the upcoming day is tomorrow when it has classes`() {
        val thisWeek = week("2026-12-21", "TUESDAY" to day)
        val up = upcomingDay(LocalDate.of(2026, 12, 21), thisWeek, null)!!
        assertEquals(LocalDate.of(2026, 12, 22), up.date)
        assertEquals(3, up.classes.size)
    }

    @Test
    fun `the upcoming day skips days without classes and today itself`() {
        val thisWeek = week("2026-12-21", "MONDAY" to day, "THURSDAY" to day.take(1))
        val up = upcomingDay(LocalDate.of(2026, 12, 21), thisWeek, null)!!
        assertEquals(LocalDate.of(2026, 12, 24), up.date)
        assertEquals(1, up.classes.size)
    }

    @Test
    fun `the upcoming day goes to next week when this one has no later class`() {
        val thisWeek = week("2026-12-21", "MONDAY" to day)
        val nextWeek = week("2026-12-28", "WEDNESDAY" to day)
        val up = upcomingDay(LocalDate.of(2026, 12, 21), thisWeek, nextWeek)!!
        assertEquals(LocalDate.of(2026, 12, 30), up.date)
    }

    @Test
    fun `no upcoming day when neither week has one`() {
        val thisWeek = week("2026-12-21")
        assertNull(upcomingDay(LocalDate.of(2026, 12, 21), thisWeek, week("2026-12-28")))
        assertNull(upcomingDay(LocalDate.of(2026, 12, 21), thisWeek, null))
    }

    @Test
    fun `Inicio's next day is Mañana when it is the day after today, with its first class and count`() {
        val thisWeek = week("2026-12-21", "TUESDAY" to day)
        val state = upcomingStateOf(LocalDate.of(2026, 12, 21), thisWeek, null, known = true) as UpcomingState.Day
        assertTrue(state.tomorrow)
        assertEquals("07:00", state.firstStart)
        assertEquals(3, state.count)

        val later = upcomingStateOf(LocalDate.of(2026, 12, 21), week("2026-12-21", "THURSDAY" to day), null, known = true)
        assertTrue(!(later as UpcomingState.Day).tomorrow)
    }

    @Test
    fun `an unread next week is not the same as having no classes`() {
        val thisWeek = week("2026-12-21")
        val date = LocalDate.of(2026, 12, 21)
        assertEquals(UpcomingState.Unknown, upcomingStateOf(date, thisWeek, null, known = false))
        assertEquals(UpcomingState.None, upcomingStateOf(date, thisWeek, week("2026-12-28"), known = true))
    }
}
