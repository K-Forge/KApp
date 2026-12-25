package co.edu.konradlorenz.kapp.data.schedule

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.YearMonth

/** Which day Horario has open, and whether Hoy has anything to do. */
class ScheduleDaysTest {
    private val monday = LocalDate.of(2026, 12, 21)

    @Test
    fun `the week starts on the Monday, Sunday included`() {
        assertEquals(monday, weekStartOf(monday))
        assertEquals(monday, weekStartOf(monday.plusDays(6)))
        assertEquals(monday.plusDays(7), weekStartOf(monday.plusDays(7)))
    }

    @Test
    fun `midnight moves the person who was on today to the new today`() {
        assertEquals(monday.plusDays(1), dayAfterClock(open = monday, wasToday = monday, isToday = monday.plusDays(1)))
    }

    @Test
    fun `another day stays open when the date changes`() {
        assertEquals(monday.plusDays(3), dayAfterClock(open = monday.plusDays(3), wasToday = monday, isToday = monday.plusDays(1)))
    }

    @Test
    fun `nothing moves while the date is the same`() {
        assertEquals(monday, dayAfterClock(open = monday, wasToday = monday, isToday = monday))
    }

    @Test
    fun `Hoy is needed only when another day or month is open`() {
        assertTrue(isOnToday(false, monday, YearMonth.of(2026, 1), monday))
        assertFalse(isOnToday(false, monday.plusDays(1), YearMonth.of(2026, 12), monday))
        assertTrue(isOnToday(true, monday.plusDays(20), YearMonth.of(2026, 12), monday))
        assertFalse(isOnToday(true, monday, YearMonth.of(2027, 1), monday))
    }

    @Test
    fun `a swipe moves one day, across the week's edge`() {
        val sunday = monday.plusDays(6)
        assertEquals(monday.plusDays(1), swipeTarget(twoDays = false, open = monday, step = 1))
        assertEquals(monday.plusDays(7), swipeTarget(twoDays = false, open = sunday, step = 1))
        assertEquals(monday.minusDays(1), swipeTarget(twoDays = false, open = monday, step = -1))
    }

    @Test
    fun `in 2 dias a swipe from the weekend skips the same pair`() {
        val saturday = monday.plusDays(5)
        val sunday = monday.plusDays(6)
        // Forward is Monday, back is Friday, from either day of the pair.
        assertEquals(monday.plusDays(7), swipeTarget(twoDays = true, open = saturday, step = 1))
        assertEquals(monday.plusDays(7), swipeTarget(twoDays = true, open = sunday, step = 1))
        assertEquals(monday.plusDays(4), swipeTarget(twoDays = true, open = saturday, step = -1))
        assertEquals(monday.plusDays(4), swipeTarget(twoDays = true, open = sunday, step = -1))
        // Before the weekend it is one day, as in Dia.
        assertEquals(monday.plusDays(5), swipeTarget(twoDays = true, open = monday.plusDays(4), step = 1))
    }

    @Test
    fun `a week that was not read has no day known to be empty`() {
        assertEquals(emptyList<Int>(), emptyWeekdays(read = false) { 0 })
        assertEquals(listOf(1, 3, 5, 6), emptyWeekdays(read = true) { if (it == 0 || it == 2 || it == 4) 1 else 0 })
        assertEquals((0..6).toList(), emptyWeekdays(read = true) { 0 })
    }

    @Test
    fun `a list of days is said with commas and a last y`() {
        assertEquals("", listInSpanish(emptyList()))
        assertEquals("martes", listInSpanish(listOf("martes")))
        assertEquals("martes y jueves", listInSpanish(listOf("martes", "jueves")))
        assertEquals("martes, jueves, viernes y domingo", listInSpanish(listOf("martes", "jueves", "viernes", "domingo")))
    }
}
