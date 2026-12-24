package co.edu.konradlorenz.kapp.data.schedule

import co.edu.konradlorenz.kapp.ui.schedule.ScheduleView
import org.junit.Assert.assertEquals
import org.junit.Test

/** The view Horario remembers, by the names iOS stores it under. */
class ScheduleViewKeyTest {
    @Test
    fun `every view is remembered under the name iOS uses`() {
        assertEquals(listOf("day", "twoDays", "week", "month"), ScheduleViewKey.entries.map { it.stored })
        ScheduleViewKey.entries.forEach { assertEquals(it.name, ScheduleView.valueOf(it.name).name) }
        assertEquals(ScheduleViewKey.entries.size, ScheduleView.entries.size)
    }

    @Test
    fun `what was stored comes back, and nothing known is Dia`() {
        ScheduleViewKey.entries.forEach { assertEquals(it, ScheduleViewKey.of(it.stored)) }
        assertEquals(ScheduleViewKey.Day, ScheduleViewKey.of(null))
        assertEquals(ScheduleViewKey.Day, ScheduleViewKey.of("year"))
    }
}
