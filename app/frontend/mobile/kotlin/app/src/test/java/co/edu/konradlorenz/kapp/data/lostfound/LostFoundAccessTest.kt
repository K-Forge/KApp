package co.edu.konradlorenz.kapp.data.lostfound

import co.edu.konradlorenz.kapp.data.session.ProfileRole
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Who is offered lost and found, and how an object says where and when. */
class LostFoundAccessTest {

    @Test
    fun `student, professor and staff are offered it`() {
        listOf(ProfileRole.Student, ProfileRole.Professor, ProfileRole.Staff).forEach {
            assertTrue("$it", canUseLostAndFound(it))
        }
    }

    @Test
    fun `a visitor, an account with no role and a role not known yet are not`() {
        assertFalse(canUseLostAndFound(ProfileRole.Guest))
        assertFalse(canUseLostAndFound(ProfileRole.Unassigned))
        assertFalse(canUseLostAndFound(null))
    }

    @Test
    fun `a place names the building, the floor and the space, never a code`() {
        assertEquals("Edificio Central", Place("EC", "Edificio Central").text())
        assertEquals("Edificio Central · Piso 2", Place("EC", "Edificio Central", "P2", "Piso 2").text())
        assertEquals(
            "CPC 1 · Piso 1 · Cafetería",
            Place("CPC1", "CPC 1", "P1", "Piso 1", "P1-CAFETERIA", "Cafetería").text(),
        )
    }

    @Test
    fun `the day is short and in Spanish, and a date that cannot be read is shown as sent`() {
        assertEquals("22 de dic.", foundOnText("2026-12-22"))
        assertEquals("5 de ene.", foundOnText("2026-01-05"))
        assertEquals("pronto", foundOnText("pronto"))
    }
}
