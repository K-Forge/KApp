package co.edu.konradlorenz.kapp.data.semaphore

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PlanPaintingTest {
    // a (1) -> b (2) -> c (3); the student is in progress at level 3 with "now", has passed "p".
    private val pensum = fixturePensum(
        fixtureCourse("p", 1), fixtureCourse("now", 3), fixtureCourse("a", 4),
        fixtureCourse("b", 5, listOf("a")), fixtureCourse("c", 6, listOf("b")),
        fixtureCourse("pa", 4, listOf("p")), fixtureCourse("n2", 4, listOf("now")),
        fixtureCourse("fail", 2),
    )

    private val student = StudentSemaphore(
        "P", "T", currentLevel = 3, source = "TEST", readAt = "x",
        courses = listOf(
            StudentProgressCourse("p", "PASSED", period = "20251"),
            StudentProgressCourse("now", "IN_PROGRESS", period = "20252"),
            StudentProgressCourse("fail", "FAILED", period = "20251"),
        ),
    )

    private fun items(vararg moves: Pair<String, Int>): List<SemaphoreItem> {
        val plan = AcademicPlan("1", "Plan", "T", true, moves.map { Placement(it.first, it.second) })
        return buildSemaphore(pensum, student, emptySet(), plan).flatMap { it.items }
    }

    private val links = canvasLinks(pensum)
    private val period = studentPeriod(pensum, student)

    private fun warnings(vararg moves: Pair<String, Int>) = orderWarnings(items(*moves), links, period)

    @Test
    fun `the pensum as published warns of nothing`() {
        assertTrue(warnings().isEmpty())
    }

    @Test
    fun `a course put before its prerequisite turns the line, and in the same semester too`() {
        assertEquals(listOf(CanvasLink("a", "b")), warnings("b" to 4))
        assertEquals(listOf(CanvasLink("a", "b")), warnings("b" to 5, "a" to 5))
    }

    @Test
    fun `moving a prerequisite later than what needs it warns on that line`() {
        assertEquals(listOf(CanvasLink("a", "b")), warnings("a" to 6))
    }

    @Test
    fun `a passed prerequisite never warns, and one in progress is at the current level`() {
        assertTrue(warnings("pa" to 4).isEmpty())
        assertEquals(listOf(CanvasLink("now", "n2")), warnings("n2" to 3))
        assertTrue(warnings("n2" to 4).isEmpty())
    }

    @Test
    fun `the notice names the course that goes first, or the one now too early`() {
        val moved = items("b" to 4)
        val w = orderWarnings(moved, links, period)
        assertEquals("a", (orderNotice("b", moved, w) as OrderNotice.GoesFirst).first.course.pensumItemCode)
        val later = items("a" to 6)
        val w2 = orderWarnings(later, links, period)
        assertEquals("b", (orderNotice("a", later, w2) as OrderNotice.TooEarly).dependent.course.pensumItemCode)
        assertNull(orderNotice("c", moved, w))
    }

    @Test
    fun `only what is still ahead can be painted, and the same semester writes nothing`() {
        val all = items().associateBy { it.course.pensumItemCode }
        assertEquals(PaintOutcome.Place(6), paintOutcome(all.getValue("a"), 6))
        assertEquals(PaintOutcome.Same, paintOutcome(all.getValue("a"), 4))
        assertEquals(PaintOutcome.Refused(CourseStatus.Passed), paintOutcome(all.getValue("p"), 5))
        assertEquals(PaintOutcome.Refused(CourseStatus.InProgress), paintOutcome(all.getValue("now"), 5))
        assertEquals(PaintOutcome.Refused(CourseStatus.Failed), paintOutcome(all.getValue("fail"), 5))
    }

    @Test
    fun `the semester of a level counts from the current one`() {
        val all = items()
        // Two periods studied, 20251 and 20252, the second in progress at level 3.
        assertEquals(2, semesterOfLevel(all, period, 3))
        assertEquals(4, semesterOfLevel(all, period, 5))
        assertNull(semesterOfLevel(all, period, 2))
    }
}
