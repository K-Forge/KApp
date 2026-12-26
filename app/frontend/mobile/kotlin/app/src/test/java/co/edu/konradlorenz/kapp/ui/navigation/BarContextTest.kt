package co.edu.konradlorenz.kapp.ui.navigation

import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.dayPlan
import co.edu.konradlorenz.kapp.ui.home.DayState
import co.edu.konradlorenz.kapp.data.schedule.durationWords
import java.time.LocalDate
import java.time.LocalTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BarContextTest {

    private val today = LocalDate.of(2026, 12, 21)

    /** The day as Inicio read it for [date], at the time it is [now]. */
    private fun barContext(day: DayState?, now: LocalTime, hasMap: Boolean, date: LocalDate = today) =
        barContext(day?.let { BarDay(date, it) }, today, now, hasMap)

    private fun occurrence(name: String, start: String, end: String, room: String? = "405") = ClassOccurrence(
        sectionCode = name,
        sinuCode = name,
        courseName = name,
        group = "1",
        professor = "",
        startTime = start,
        endTime = end,
        blocks = 2,
        sede = "Sede Principal",
        buildingCode = "EC",
        room = room,
        color = "#539392",
    )

    private fun day(vararg classes: ClassOccurrence, at: String = "08:00") =
        DayState.Classes(dayPlan(classes.toList(), LocalTime.parse(at)))

    @Test
    fun `a class coming up gives its name, the minutes left and its room`() {
        val context = barContext(day(occurrence("Redes", "10:00", "11:45")), LocalTime.parse("09:15"), hasMap = true)
        context as BarContext.Lesson
        assertEquals("Redes", context.course)
        assertEquals(45, context.startsInMinutes)
        assertEquals("405", context.room)
    }

    @Test
    fun `the minutes are worked out at the time it is, not at the time the day was read`() {
        val read = day(occurrence("Redes", "10:00", "11:45"), at = "08:00")
        val later = barContext(read, LocalTime.parse("09:50"), hasMap = true) as BarContext.Lesson
        assertEquals(10, later.startsInMinutes)
    }

    @Test
    fun `a class under way has no minutes to wait`() {
        val context = barContext(day(occurrence("Redes", "10:00", "11:45")), LocalTime.parse("10:30"), hasMap = true)
        assertNull((context as BarContext.Lesson).startsInMinutes)
    }

    @Test
    fun `with every class over it offers to find a room`() {
        val context = barContext(day(occurrence("Redes", "10:00", "11:45")), LocalTime.parse("13:00"), hasMap = true)
        assertEquals(BarContext.FindRoom, context)
    }

    @Test
    fun `a timetable that was not read offers a room and never a class`() {
        for (unread in listOf(null, DayState.Loading, DayState.Unavailable, DayState.NoSchedule, DayState.NoClassesToday)) {
            assertEquals(BarContext.FindRoom, barContext(unread, LocalTime.parse("09:00"), hasMap = true))
        }
    }

    @Test
    fun `a role with no map has no capsule at all`() {
        assertNull(barContext(day(occurrence("Redes", "10:00", "11:45")), LocalTime.parse("09:00"), hasMap = false))
        assertNull(barContext(null, LocalTime.parse("09:00"), hasMap = false))
    }

    @Test
    fun `a class without a room is still offered`() {
        val context = barContext(day(occurrence("Redes", "10:00", "11:45", room = null)), LocalTime.parse("09:00"), hasMap = true)
        assertTrue(context is BarContext.Lesson)
        assertNull((context as BarContext.Lesson).room)
    }

    @Test
    fun `a day read yesterday is not offered as today's`() {
        val yesterday = day(occurrence("Redes", "10:00", "11:45"))
        val context = barContext(yesterday, LocalTime.parse("09:00"), hasMap = true, date = today.minusDays(1))
        assertEquals(BarContext.FindRoom, context)
    }

    @Test
    fun `the wait is said in whole hours and minutes, never rounded down`() {
        assertEquals("1 hora", durationWords(60))
        assertEquals("1 hora y 1 minuto", durationWords(61))
        assertEquals("1 hora y 59 minutos", durationWords(119))
    }
}
