package co.edu.konradlorenz.kapp.ui.home

import co.edu.konradlorenz.kapp.data.network.AcademicInfo
import co.edu.konradlorenz.kapp.data.network.UserProfile
import co.edu.konradlorenz.kapp.data.session.ProfileRole
import co.edu.konradlorenz.kapp.ui.navigation.destinationsFor
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The two pieces of Inicio that are arithmetic rather than layout: the greeting the band prints,
 * and the two segments of the progress bar. Both can be pinned down now, even though nothing calls
 * schedule-service or semaphore-service yet.
 */
class HomeUiStateTest {

    @Test
    fun `greets by first name and abbreviates to two initials`() {
        val student = student("Pepe Pérez")
        assertEquals("Pepe", student.firstName)
        assertEquals("PP", student.initials)
    }

    @Test
    fun `a profile greets by its first given name, with given name and surname initials`() {
        val professor = UserProfile(
            id = "6b2d9e40-1c3f-4a57-8e69-0d1f2a3b4c5d",
            email = "laura.gomez@konradlorenz.edu.co",
            firstName = "Laura Marcela",
            lastName = "Gómez Restrepo",
            roles = listOf("ROLE_PROFESSOR"),
            active = true,
        )
        assertEquals(Student(firstName = "Laura", initials = "LG"), professor.toStudent())
    }

    @Test
    fun `a student profile brings the programme`() {
        val student = UserProfile(
            id = "3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73",
            email = "pepito.perez@konradlorenz.edu.co",
            firstName = "Pepito",
            lastName = "Perez Gomez",
            roles = listOf("ROLE_STUDENT"),
            active = true,
            academic = AcademicInfo("506", "Ingeniería de Sistemas", "1015", 8),
        )
        assertEquals("Ingeniería de Sistemas", student.toStudent().programme)
    }

    @Test
    fun `a third surname does not add a third initial`() {
        assertEquals("PP", student("Pepe Pérez Gómez").initials)
    }

    @Test
    fun `one word gives one initial rather than a doubled one`() {
        val student = student("Pepe")
        assertEquals("Pepe", student.firstName)
        assertEquals("P", student.initials)
    }

    @Test
    fun `a lowercase name still gives uppercase initials`() {
        assertEquals("PP", student("pepe pérez").initials)
    }

    @Test
    fun `extra whitespace does not become an initial`() {
        assertEquals("PP", student("  Pepe   Pérez  ").initials)
    }

    @Test
    fun `an empty name produces an empty greeting instead of failing`() {
        val student = student("   ")
        assertEquals("", student.firstName)
        assertEquals("", student.initials)
    }

    @Test
    fun `the bar segments are shares of the whole pensum, not of each other`() {
        val semester = SemesterState.Ready(
            level = 8,
            coursesInProgress = 5,
            creditsPassed = 112,
            creditsInProgress = 15,
            creditsRemaining = 15,
            totalCredits = 142,
            percentComplete = 78.9,
        )
        // The widths HomeAndroid.dc.html draws: 78.9% green, 10.6% lime.
        assertEquals(0.789f, semester.passedFraction, 0.001f)
        assertEquals(0.106f, semester.inProgressFraction, 0.001f)
    }

    @Test
    fun `an empty pensum leaves the bar empty instead of dividing by zero`() {
        val semester = SemesterState.Ready(
            level = 1,
            coursesInProgress = 0,
            creditsPassed = 0,
            creditsInProgress = 0,
            creditsRemaining = 0,
            totalCredits = 0,
            percentComplete = 0.0,
        )
        assertEquals(0f, semester.passedFraction, 0f)
        assertEquals(0f, semester.inProgressFraction, 0f)
    }

    @Test
    fun `an account with no role gets the card saying to contact TI, and reads nothing`() {
        val role = ProfileRole.Unassigned
        assertEquals(Headline.NoRole, headlineFor(destinationsFor(role), noRole = true))
        assertEquals(HomeReads(day = false, semester = false), homeReadsFor(role))
    }

    @Test
    fun `staff and an unknown role get no headline card, and read nothing`() {
        assertEquals(Headline.None, headlineFor(destinationsFor(ProfileRole.Staff), noRole = false))
        assertEquals(Headline.None, headlineFor(destinationsFor(null), noRole = false))
        assertEquals(HomeReads(day = false, semester = false), homeReadsFor(ProfileRole.Staff))
        assertEquals(HomeReads(day = false, semester = false), homeReadsFor(null))
    }

    @Test
    fun `a visitor reads none of Inicio's cards, whose calls would be refused`() {
        assertEquals(HomeReads(day = false, semester = false), homeReadsFor(ProfileRole.Guest))
    }

    @Test
    fun `a student reads the day and the semester, a professor only the day`() {
        assertEquals(Headline.Day, headlineFor(destinationsFor(ProfileRole.Student), noRole = false))
        assertEquals(HomeReads(day = true, semester = true), homeReadsFor(ProfileRole.Student))
        assertEquals(Headline.Day, headlineFor(destinationsFor(ProfileRole.Professor), noRole = false))
        assertEquals(HomeReads(day = true, semester = false), homeReadsFor(ProfileRole.Professor))
    }
}
