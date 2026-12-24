package co.edu.konradlorenz.kapp.ui.navigation

import co.edu.konradlorenz.kapp.data.session.ProfileRole
import co.edu.konradlorenz.kapp.data.session.Session
import co.edu.konradlorenz.kapp.ui.navigation.KAppDestination.Home
import co.edu.konradlorenz.kapp.ui.navigation.KAppDestination.Map
import co.edu.konradlorenz.kapp.ui.navigation.KAppDestination.Profile
import co.edu.konradlorenz.kapp.ui.navigation.KAppDestination.Schedule
import co.edu.konradlorenz.kapp.ui.navigation.KAppDestination.Semaphore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The table of tabs by profile role in issue #46, how the role is read out of `roles`, and the
 * screen the app opens on.
 */
class DestinationsForTest {

    @Test
    fun `a student sees every tab`() {
        assertEquals(
            listOf(Profile, Semaphore, Home, Map, Schedule),
            destinationsFor(ProfileRole.Student),
        )
    }

    @Test
    fun `a professor has no semaphore`() {
        assertEquals(listOf(Profile, Home, Map, Schedule), destinationsFor(ProfileRole.Professor))
    }

    @Test
    fun `staff has neither semaphore nor timetable`() {
        assertEquals(listOf(Profile, Home, Map), destinationsFor(ProfileRole.Staff))
    }

    @Test
    fun `an account with no role sees Inicio, Mapa and Perfil`() {
        assertEquals(ProfileRole.Unassigned, ProfileRole.of(listOf("ROLE_UNASSIGNED")))
        assertEquals(listOf(Profile, Home, Map), destinationsFor(ProfileRole.Unassigned))
    }

    @Test
    fun `a visitor has the map and nothing else`() {
        assertEquals(ProfileRole.Guest, ProfileRole.of(listOf("ROLE_GUEST")))
        assertEquals(listOf(Map), destinationsFor(ProfileRole.Guest))
    }

    @Test
    fun `an unknown role gets only what every role shares`() {
        assertEquals(listOf(Profile, Home, Map), destinationsFor(null))
    }

    @Test
    fun `the profile role is found among permissions, wherever it is`() {
        assertEquals(ProfileRole.Staff, ProfileRole.of(listOf("ROLE_ADMIN", "ROLE_STAFF")))
    }

    @Test
    fun `permissions alone are no profile role`() {
        assertEquals(null, ProfileRole.of(listOf("ROLE_ADMIN", "ROLE_RECEPTION")))
    }

    private fun session(roles: List<String>, refreshToken: String? = "refresh-1") = Session(
        accessToken = "access-1",
        accessExpiresAt = 2_000_000L,
        refreshToken = refreshToken,
        refreshExpiresAt = refreshToken?.let { 3_000_000L },
        userId = "3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73",
        tokenRoles = roles,
    )

    @Test
    fun `with no session the app opens on the login`() {
        assertNull(firstScreenFor(null))
    }

    @Test
    fun `a visitor opens on the map, with no Inicio to go back to`() {
        assertEquals(Map, firstScreenFor(session(listOf("ROLE_GUEST"), refreshToken = null)))
    }

    @Test
    fun `every university account opens on Inicio, an account with no role too`() {
        for (role in listOf("ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_UNASSIGNED")) {
            assertEquals(role, Home, firstScreenFor(session(listOf(role))))
        }
        assertEquals(Home, firstScreenFor(session(listOf("ROLE_ADMIN"))))
    }
}
