package co.edu.konradlorenz.kapp.ui.map

import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Test

/** How Mapa tells a visitor when their pass ends: today or tomorrow, at what time. */
class VisitorPassEndTest {

    private val bogota = ZoneId.of("America/Bogota")

    private fun at(day: Int, hour: Int, minute: Int) =
        ZonedDateTime.of(2026, 12, day, hour, minute, 0, 0, bogota).toInstant().toEpochMilli()

    @Test
    fun `a pass redeemed this morning ends tomorrow morning`() {
        val redeemed = at(18, 9, 27)
        assertEquals(VisitorPassEnd(tomorrow = true, time = "09:27"), visitorPassEnd(redeemed + 86_400_000, redeemed, bogota))
    }

    @Test
    fun `the morning after, it ends today`() {
        assertEquals(VisitorPassEnd(tomorrow = false, time = "09:27"), visitorPassEnd(at(19, 9, 27), at(19, 7, 5), bogota))
    }

    @Test
    fun `the day is the phone's, not UTC's`() {
        // 19:30 in Bogotá is already the next day in UTC.
        assertEquals(VisitorPassEnd(tomorrow = false, time = "23:45"), visitorPassEnd(at(18, 23, 45), at(18, 19, 30), bogota))
    }
}
