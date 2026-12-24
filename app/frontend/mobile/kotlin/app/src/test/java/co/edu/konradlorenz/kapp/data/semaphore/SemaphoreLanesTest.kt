package co.edu.konradlorenz.kapp.data.semaphore

import co.edu.konradlorenz.kapp.data.network.KAppApi
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class SemaphoreLanesTest {
    @Test
    fun `a chain shares one row and chains that overlap in levels get their own`() {
        val p = fixturePensum(
            fixtureCourse("a", 1), fixtureCourse("b", 2, listOf("a")), fixtureCourse("c", 3, listOf("b")),
            fixtureCourse("x", 2), fixtureCourse("y", 3, listOf("x")),
        )
        val rows = layoutLanes(p).rows
        assertEquals(rows["a"], rows["b"])
        assertEquals(rows["b"], rows["c"])
        assertEquals(rows["x"], rows["y"])
        assertNotEquals(rows["a"], rows["x"])
    }

    @Test
    fun `chains that never share a level pack into the same row`() {
        val p = fixturePensum(fixtureCourse("a", 1), fixtureCourse("b", 2, listOf("a")), fixtureCourse("c", 4))
        val rows = layoutLanes(p).rows
        assertEquals(rows["a"], rows["c"])
    }

    @Test
    fun `bands go main, electives, then the last area, with half a row between`() {
        val p = fixturePensum(
            fixtureCourse("m", 1), fixtureCourse("e", 1, elective = true), fixtureCourse("f", 1, area = "Z"),
        )
        val l = layoutLanes(p)
        assertEquals(0f, l.rows.getValue("m"))
        assertEquals(1.5f, l.rows.getValue("e"))
        assertEquals(3f, l.rows.getValue("f"))
        assertEquals(4.5f, l.height)
    }

    @Test
    fun `the same pensum always gives the same rows`() {
        val p = fixturePensum(fixtureCourse("a", 1), fixtureCourse("b", 2, listOf("a")), fixtureCourse("c", 1))
        assertEquals(layoutLanes(p), layoutLanes(p))
    }

    @Test
    fun `a cycle still lays out every course`() {
        val p = fixturePensum(fixtureCourse("a", 1, listOf("b")), fixtureCourse("b", 2, listOf("a")))
        assertEquals(setOf("a", "b"), layoutLanes(p).rows.keys)
    }

    @Test
    fun `one link per prerequisite in the pensum`() {
        val p = fixturePensum(fixtureCourse("a", 1), fixtureCourse("b", 2, listOf("a", "ghost")))
        assertEquals(listOf(CanvasLink("a", "b")), canvasLinks(p))
    }

    @Test
    fun `an elbow leaves the right edge, turns in the gap and enters the left edge`() {
        val g = CanvasGeometry()
        val pts = g.elbow(fromLevel = 1, fromRow = 0f, toLevel = 2, toRow = 2f)
        assertEquals(CanvasPoint(168f, 49f), pts.first())
        assertEquals(CanvasPoint(192f, 49f), pts[1])
        assertEquals(CanvasPoint(192f, 209f), pts[2])
        assertEquals(CanvasPoint(216f, 209f), pts.last())
    }

    @Test
    fun `the real 1015 pensum is laid out whole, in a few rows, chains on one row`() {
        val p: Pensum = KAppApi.json.decodeFromString(File("src/demo/assets/demo/get/api/catalog/pensums/1015.json").readText())
        val l = layoutLanes(p)
        assertEquals(p.courses.size, l.rows.size)
        val byCode = p.courses.associateBy { it.pensumItemCode }
        // Every course sits where no other course of its own row and level is.
        val cells = p.courses.groupBy { l.rows.getValue(it.pensumItemCode) to it.level }
        assertTrue(cells.values.all { it.size == 1 })
        // The first prerequisite of a course that continues a chain shares its row somewhere.
        assertTrue(p.courses.any { c -> c.prerequisites.any { l.rows[it] == l.rows[c.pensumItemCode] && byCode.containsKey(it) } })
        assertTrue(l.height < 30)
    }
}
