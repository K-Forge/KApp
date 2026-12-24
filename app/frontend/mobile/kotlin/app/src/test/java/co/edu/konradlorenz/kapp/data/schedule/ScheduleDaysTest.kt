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
}
