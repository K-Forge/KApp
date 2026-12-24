package co.edu.konradlorenz.kapp.ui.profile

import co.edu.konradlorenz.kapp.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The profile role Perfil names, out of `roles`. */
class RoleLabelTest {

    @Test
    fun `an account with no role reads Sin rol, whatever permissions it has`() {
        assertEquals(R.string.profile_role_unassigned, roleLabel(listOf("ROLE_UNASSIGNED")))
        assertEquals(R.string.profile_role_unassigned, roleLabel(listOf("ROLE_ADMIN", "ROLE_UNASSIGNED")))
    }

    @Test
    fun `permissions alone, or a visitor, name no role`() {
        assertNull(roleLabel(listOf("ROLE_ADMIN")))
        assertNull(roleLabel(listOf("ROLE_GUEST")))
        assertNull(roleLabel(emptyList()))
    }

    @Test
    fun `each profile role has its own word`() {
        assertEquals(R.string.profile_role_student, roleLabel(listOf("ROLE_STUDENT")))
        assertEquals(R.string.profile_role_professor, roleLabel(listOf("ROLE_PROFESSOR")))
        assertEquals(R.string.profile_role_staff, roleLabel(listOf("ROLE_STAFF", "ROLE_ADMIN")))
    }
}
