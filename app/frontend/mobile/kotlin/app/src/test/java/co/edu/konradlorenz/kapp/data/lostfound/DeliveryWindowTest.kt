package co.edu.konradlorenz.kapp.data.lostfound

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Duration
import java.time.Instant

/** The time a code has left comes from the server's two timestamps of one answer, never from the phone. */
class DeliveryWindowTest {

    private val serverNow = Instant.parse("2026-12-23T17:05:00Z")

    @Test
    fun `a fresh code has its ten minutes whatever the phone clock says`() {
        // The phone is an hour ahead or behind: it is not an input, so the answer cannot change.
        val left = DeliveryWindow.leftOnArrival(serverNow.plus(Duration.ofMinutes(10)), serverNow)
        assertEquals(Duration.ofMinutes(10), left)
    }

    @Test
    fun `a code issued a little earlier has what is left`() {
        assertEquals(
            Duration.ofMinutes(7),
            DeliveryWindow.leftOnArrival(serverNow.plus(Duration.ofMinutes(7)), serverNow),
        )
    }

    @Test
    fun `an expired code has nothing left, and never a negative time`() {
        assertEquals(Duration.ZERO, DeliveryWindow.leftOnArrival(serverNow.minusSeconds(30), serverNow))
    }

    @Test
    fun `no more than the contract's ten minutes`() {
        assertEquals(DeliveryWindow.VALID, DeliveryWindow.leftOnArrival(serverNow.plus(Duration.ofHours(3)), serverNow))
    }

    @Test
    fun `without the server's date or a readable expiry it is the ten minutes of the contract`() {
        assertEquals(DeliveryWindow.VALID, DeliveryWindow.leftOnArrival(serverNow, null))
        assertEquals(DeliveryWindow.VALID, DeliveryWindow.leftOnArrival(null, serverNow))
    }

    @Test
    fun `an issued code prints no code`() {
        assertEquals(false, IssuedCode("6BTH4WNC", serverNow, serverNow).toString().contains("6BTH4WNC"))
    }
}
