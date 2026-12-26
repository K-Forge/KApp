package co.edu.konradlorenz.kapp.data.lostfound

import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The hand-in form's own checks: what the contract refuses is not sent, and the code is never printed. */
class HandInFormTest {

    private val now = Instant.parse("2026-12-23T17:00:00Z")

    private fun form(
        code: String = "k7qm 2xrp",
        category: String? = "KEYS",
        description: String = "Llavero azul con tres llaves",
        building: String? = "EC",
        floor: String? = null,
        space: String? = null,
        foundAt: Instant = now.minusSeconds(3600),
    ) = HandInForm(code, category, description, building, floor, space, foundAt)

    @Test
    fun `a complete form has no issues and the code is sent in capitals without spaces`() {
        val form = form()
        assertTrue(form.issues(now).isEmpty())
        assertEquals("K7QM2XRP", form.request().handInCode)
    }

    @Test
    fun `a missing category, building or a space without a floor name their fields`() {
        assertEquals(HandInIssue.CategoryMissing, form(category = null).issues(now)[HandInField.Category])
        assertEquals(HandInIssue.PlaceMissing, form(building = null).issues(now)[HandInField.Place])
        assertEquals(HandInIssue.PlaceMissing, form(space = "CAFE").issues(now)[HandInField.Place])
        assertTrue(form(floor = "P2", space = "CAFE").issues(now).isEmpty())
    }

    @Test
    fun `the description counts after trimming, from 5 to 300`() {
        assertEquals(HandInIssue.DescriptionShort, form(description = "  abcd  ").issues(now)[HandInField.Description])
        assertNull(form(description = "  abcde  ").issues(now)[HandInField.Description])
        assertNull(form(description = "x".repeat(300)).issues(now)[HandInField.Description])
        assertEquals(HandInIssue.DescriptionLong, form(description = "x".repeat(301)).issues(now)[HandInField.Description])
    }

    @Test
    fun `a date in the future or older than 30 days is not sent`() {
        assertEquals(HandInIssue.FoundInTheFuture, form(foundAt = now.plusSeconds(1)).issues(now)[HandInField.FoundAt])
        assertNull(form(foundAt = now).issues(now)[HandInField.FoundAt])
        assertNull(form(foundAt = now.minusSeconds(30L * 24 * 3600)).issues(now)[HandInField.FoundAt])
        assertEquals(
            HandInIssue.FoundTooLongAgo,
            form(foundAt = now.minusSeconds(30L * 24 * 3600 + 1)).issues(now)[HandInField.FoundAt],
        )
    }

    @Test
    fun `a code of the wrong length or with a letter outside the alphabet is not sent`() {
        for (bad in listOf("", "K7QM2XR", "K7QM2XRPA", "K7QM2XR0", "K7QM2XRO", "K7QM2XR1", "K7QM2XRI", "K7QM2XRL", "K7QM-2XR")) {
            assertEquals(bad, HandInIssue.CodeShape, form(code = bad).issues(now)[HandInField.Code])
        }
    }

    @Test
    fun `the time goes with the campus offset and no fraction`() {
        val request = form(foundAt = Instant.parse("2026-12-22T19:35:00.987Z")).request()
        assertEquals("2026-12-22T14:35:00-05:00", request.foundAt)
    }

    @Test
    fun `the code is in no printed form`() {
        val form = form(code = "K7QM2XRP")
        assertFalse(form.toString().contains("K7QM2XRP"))
        assertFalse(form.request().toString().contains("K7QM2XRP"))
    }

    @Test
    fun `an API field name is the form's field`() {
        assertEquals(HandInField.Place, HandInForm.fieldNamed("place.floorCode"))
        assertEquals(HandInField.Place, HandInForm.fieldNamed("place.buildingCode"))
        assertEquals(HandInField.Code, HandInForm.fieldNamed("handInCode"))
        assertNull(HandInForm.fieldNamed("other"))
        assertNull(HandInForm.fieldNamed(null))
    }

    @Test
    fun `it is the same object when only the code changes`() {
        assertTrue(form().isSameObjectAs(form(code = "AAAAAAAA")))
        assertFalse(form().isSameObjectAs(form(description = "Otra cosa distinta")))
    }
}
