package co.edu.konradlorenz.kapp.data.semaphore

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SemaphoreChainsTest {
    private fun graph(vararg c: PensumCourse) = PrerequisiteGraph(c.toList())

    @Test
    fun `a chain opens everything after it and requires everything before it`() {
        val g = graph(fixtureCourse("a", 1), fixtureCourse("b", 2, listOf("a")), fixtureCourse("c", 3, listOf("b")))
        assertEquals(2, g.opens("a"))
        assertEquals(setOf("b", "c"), g.downstream("a"))
        assertEquals(setOf("a", "b"), g.upstream("c"))
        assertEquals(setOf("a", "b", "c"), g.chain("b"))
    }

    @Test
    fun `a diamond counts the course at the bottom once`() {
        val g = graph(
            fixtureCourse("a", 1), fixtureCourse("b", 2, listOf("a")), fixtureCourse("c", 2, listOf("a")),
            fixtureCourse("d", 3, listOf("b", "c")),
        )
        assertEquals(3, g.opens("a"))
        assertEquals(setOf("a", "b", "c"), g.upstream("d"))
    }

    @Test
    fun `a course that opens nothing says zero`() {
        val g = graph(fixtureCourse("a", 1), fixtureCourse("b", 2))
        assertEquals(0, g.opens("b"))
        assertEquals(setOf("b"), g.chain("b"))
    }

    @Test
    fun `a cycle in the data ends and never counts the course itself`() {
        val g = graph(
            fixtureCourse("a", 1, listOf("c")), fixtureCourse("b", 2, listOf("a")),
            fixtureCourse("c", 3, listOf("b")), fixtureCourse("s", 1, listOf("s")),
        )
        assertEquals(setOf("b", "c"), g.downstream("a"))
        assertEquals(2, g.opens("a"))
        assertEquals(0, g.opens("s"))
    }

    @Test
    fun `a prerequisite outside the pensum is ignored`() {
        val g = graph(fixtureCourse("a", 2, listOf("ghost")))
        assertTrue(g.requires("a").isEmpty())
    }
}
