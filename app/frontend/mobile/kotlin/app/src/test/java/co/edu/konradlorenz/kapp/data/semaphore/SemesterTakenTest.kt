package co.edu.konradlorenz.kapp.data.semaphore

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SemesterTakenTest {
    private val pensum = fixturePensum(
        fixtureCourse("p1", 1), fixtureCourse("p2", 2), fixtureCourse("p3", 3), fixtureCourse("p4", 4),
        fixtureCourse("back", 1), fixtureCourse("fut", 6), fixtureCourse("fail", 2),
        fixtureCourse("noper", 1),
    )

    private fun semaphore(vararg e: StudentProgressCourse) =
        StudentSemaphore("P", "T", currentLevel = 4, source = "TEST", readAt = "x", courses = e.toList())

    private fun e(code: String, status: String, period: String? = null) =
        StudentProgressCourse(code, status, period = period)

    private fun taken(s: StudentSemaphore, plan: AcademicPlan? = null): Map<String, Int> {
        val items = buildSemaphore(pensum, s, emptySet(), plan).flatMap { it.items }
        return semesterTaken(items, studentPeriod(pensum, s))
    }

    // A student who skipped a period: 20241, 20251 (nothing in 20242), 20252 is now.
    private val student = semaphore(
        e("p1", "PASSED", "20241"), e("p2", "PASSED", "20251"), e("p3", "PASSED", "20251"),
        e("fail", "FAILED", "20251"), e("p4", "IN_PROGRESS", "20252"), e("noper", "PASSED"),
    )

    @Test
    fun `past and current courses count the periods the student actually studied`() {
        val t = taken(student)
        assertEquals(1, t["p1"])
        assertEquals(2, t["p2"])
        assertEquals(2, t["p3"])
        assertEquals(3, t["p4"])
    }

    @Test
    fun `a passed course with no period has no number`() {
        assertNull(taken(student)["noper"])
    }

    @Test
    fun `a course ahead is the current position plus the distance in levels`() {
        // level 6 against current level 4: two semesters after the current, which is the third.
        assertEquals(5, taken(student)["fut"])
    }

    @Test
    fun `a plan moves the number of a course ahead`() {
        val plan = AcademicPlan("1", "Plan", "T", true, listOf(Placement("fut", plannedLevel = 8)))
        assertEquals(7, taken(student, plan)["fut"])
    }

    @Test
    fun `a failed course gets the semester in which it is repeated`() {
        assertEquals(4, taken(student)["fail"])
    }

    @Test
    fun `a course left behind and not planned has no number, and a plan to the future gives one`() {
        assertNull(taken(student)["back"])
        val plan = AcademicPlan("1", "Plan", "T", true, listOf(Placement("back", plannedLevel = 5)))
        assertEquals(4, taken(student, plan)["back"])
    }

    @Test
    fun `with nothing in progress the next semester is the one after the last studied`() {
        val s = semaphore(e("p1", "PASSED", "20241"), e("p2", "PASSED", "20251"), e("p3", "PASSED", "20252"), e("p4", "PASSED", "20261"))
        // Highest passed level 4, so the current level is 5, the fifth semester studied; level 6
        // is the one after it.
        assertEquals(6, taken(s)["fut"])
    }

    @Test
    fun `a new student with no periods starts at one`() {
        assertEquals(6, taken(semaphore())["fut"])
    }

    @Test
    fun `a current course with no period leaves the future without numbers instead of guessing`() {
        val s = semaphore(e("p1", "PASSED", "20241"), e("p4", "IN_PROGRESS"))
        assertNull(taken(s)["fut"])
    }
}
