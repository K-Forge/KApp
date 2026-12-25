package co.edu.konradlorenz.kapp.data.lostfound

import org.junit.Assert.assertEquals
import org.junit.Test

/** A send whose answer was lost: "it arrived" only on proof, and "it did not" only after a good read. */
class ArrivalTest {

    private val place = Place("EC", "Edificio Central")

    private fun handIn(id: String, category: String = "KEYS") =
        HandedInItem(id, "IN_STORAGE", category, "Llaves", place, "2026-12-22", "2026-12-22T19:41:07Z")

    private fun claim(id: String, item: String, status: String = "PENDING") =
        MyClaim(id, status, PublicItem(item, "KEYS", "Llaves", place, "2026-12-22"), "2026-12-23T13:02:44Z", "2026-12-23T13:02:44Z")

    @Test
    fun `a hand-in is there when an id appears that was not there before`() {
        assertEquals(Arrival.Arrived, handInArrival(setOf("a"), listOf(handIn("b"), handIn("a"))))
    }

    @Test
    fun `an object that looks the same but was already there is not proof`() {
        // Same category, place and day as the one sent, but its id was already in the list.
        assertEquals(Arrival.NotSeen, handInArrival(setOf("a"), listOf(handIn("a"))))
    }

    @Test
    fun `a hand-in is not seen when the list is the same, or empty`() {
        assertEquals(Arrival.NotSeen, handInArrival(emptySet(), emptyList()))
        assertEquals(Arrival.NotSeen, handInArrival(setOf("a", "b"), listOf(handIn("b"), handIn("a"))))
    }

    @Test
    fun `a hand-in cannot be affirmed or denied when the ids before or the read now are missing`() {
        assertEquals(Arrival.Unknown, handInArrival(null, listOf(handIn("b"))))
        assertEquals(Arrival.Unknown, handInArrival(setOf("a"), null))
        assertEquals(Arrival.Unknown, handInArrival(null, null))
    }

    @Test
    fun `a claim is there when the caller has a new claim on that object`() {
        val after = listOf(claim("c2", "item1"), claim("c1", "item9"))
        assertEquals(Arrival.Arrived, claimArrival("item1", setOf("c1"), after))
        assertEquals(Arrival.Arrived, claimArrival("item1", setOf("c1"), listOf(claim("c2", "item1", "CONFIRMED"))))
    }

    @Test
    fun `a claim Reception already closed still arrived`() {
        listOf("REJECTED", "CANCELLED", "COMPLETED").forEach {
            assertEquals(Arrival.Arrived, claimArrival("item1", setOf("c1"), listOf(claim("c2", "item1", it))))
        }
    }

    @Test
    fun `a new claim on another object, or an old one is not proof`() {
        assertEquals(Arrival.NotSeen, claimArrival("item1", setOf("c1"), listOf(claim("c2", "item2"))))
        assertEquals(Arrival.NotSeen, claimArrival("item1", setOf("c1"), listOf(claim("c1", "item1"))))
    }

    @Test
    fun `a claim cannot be affirmed or denied without both reads`() {
        assertEquals(Arrival.Unknown, claimArrival("item1", null, listOf(claim("c2", "item1"))))
        assertEquals(Arrival.Unknown, claimArrival("item1", setOf("c1"), null))
    }
}
