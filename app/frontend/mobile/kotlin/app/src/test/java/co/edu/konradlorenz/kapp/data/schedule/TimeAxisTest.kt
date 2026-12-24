package co.edu.konradlorenz.kapp.data.schedule

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Horario's time axis (#313): where a class goes and how tall it is, apart from any screen. SINU never
 * lets two classes cross, so the shared rows are tested with activities that are not classes yet, which
 * the sample [occurrence] stands in for.
 */
class TimeAxisTest {

    private fun occurrence(start: String, end: String, name: String = "Materia") = ClassOccurrence(
        sectionCode = "S$start$name",
        sinuCode = "59035",
        courseName = name,
        group = "51",
        professor = "",
        startTime = start,
        endTime = end,
        blocks = 2,
        sede = "Sede",
        room = "101",
        color = "#539392",
    )

    @Test
    fun `the axis runs from the first class to the last, rounded out to whole hours`() {
        val axis = timeAxisOf(listOf(occurrence("14:15", "15:45"), occurrence("19:00", "20:20")))!!
        assertEquals(14 * 60, axis.startMinute)
        assertEquals(21 * 60, axis.endMinute)
        assertEquals(7 * 60, axis.length)
        assertEquals((14..21).toList(), axis.hours)
    }

    @Test
    fun `a class that starts and ends on the hour needs no extra hour`() {
        val axis = timeAxisOf(listOf(occurrence("07:00", "09:00")))!!
        assertEquals(7 * 60, axis.startMinute)
        assertEquals(9 * 60, axis.endMinute)
    }

    @Test
    fun `a week with no classes has no axis`() {
        assertNull(timeAxisOf(emptyList()))
    }

    @Test
    fun `classes that cannot be read are not on the axis`() {
        assertNull(timeAxisOf(listOf(occurrence("--", "09:00"), occurrence("10:00", "09:00"), occurrence("09:00", "09:00"))))
        val axis = timeAxisOf(listOf(occurrence("xx:00", "09:00"), occurrence("10:00", "11:00")))!!
        assertEquals(10 * 60, axis.startMinute)
    }

    @Test
    fun `height is the duration and top is the distance from the start of the axis`() {
        val short = occurrence("14:00", "14:45", "Corta")
        val long = occurrence("16:15", "19:15", "Larga")
        val axis = timeAxisOf(listOf(short, long))!!
        val placed = placementsOf(listOf(short, long), axis).associateBy { it.occurrence.courseName }
        assertEquals(0, placed.getValue("Corta").top)
        assertEquals(45, placed.getValue("Corta").height)
        assertEquals(135, placed.getValue("Larga").top)
        assertEquals(180, placed.getValue("Larga").height)
        // Three hours is four times the 45 minutes: the gap between them shows.
        assertEquals(4, placed.getValue("Larga").height / placed.getValue("Corta").height)
        assertTrue(placed.values.all { it.column == 0 && it.columns == 1 })
    }

    @Test
    fun `a gap between two classes is distance on the axis`() {
        val a = occurrence("08:00", "10:00", "A")
        val b = occurrence("13:00", "14:00", "B")
        val axis = timeAxisOf(listOf(a, b))!!
        val placed = placementsOf(listOf(a, b), axis)
        val first = placed.first { it.occurrence == a }
        val second = placed.first { it.occurrence == b }
        assertEquals(180, second.top - (first.top + first.height))
    }

    @Test
    fun `two activities that coincide go side by side`() {
        val a = occurrence("14:00", "17:00", "A")
        val b = occurrence("16:00", "18:00", "B")
        val axis = timeAxisOf(listOf(a, b))!!
        val placed = placementsOf(listOf(b, a), axis).associateBy { it.occurrence.courseName }
        assertEquals(0, placed.getValue("A").column)
        assertEquals(1, placed.getValue("B").column)
        assertEquals(2, placed.getValue("A").columns)
        assertEquals(2, placed.getValue("B").columns)
        // Each keeps its own time.
        assertEquals(180, placed.getValue("A").height)
        assertEquals(120, placed.getValue("B").height)
    }

    @Test
    fun `a class that ends when the next starts does not share its row`() {
        val a = occurrence("08:00", "09:00", "A")
        val b = occurrence("09:00", "10:00", "B")
        val placed = placementsOf(listOf(a, b), timeAxisOf(listOf(a, b))!!)
        assertTrue(placed.all { it.columns == 1 && it.column == 0 })
    }

    @Test
    fun `a free column is reused, and separate groups do not widen each other`() {
        val long = occurrence("08:00", "12:00", "Larga")
        val one = occurrence("08:00", "09:00", "Uno")
        val two = occurrence("09:00", "10:00", "Dos")
        val later = occurrence("14:00", "15:00", "Tarde")
        val all = listOf(long, one, two, later)
        val placed = placementsOf(all, timeAxisOf(all)!!).associateBy { it.occurrence.courseName }
        assertEquals(0, placed.getValue("Uno").column)
        assertEquals(1, placed.getValue("Larga").column)
        // "Dos" takes the column "Uno" left free.
        assertEquals(0, placed.getValue("Dos").column)
        assertEquals(2, placed.getValue("Larga").columns)
        assertEquals(2, placed.getValue("Dos").columns)
        assertEquals(1, placed.getValue("Tarde").columns)
    }

    @Test
    fun `three classes at once take three columns`() {
        val all = listOf(occurrence("08:00", "10:00", "A"), occurrence("08:30", "10:00", "B"), occurrence("09:00", "10:00", "C"))
        val placed = placementsOf(all, timeAxisOf(all)!!)
        assertEquals(setOf(0, 1, 2), placed.map { it.column }.toSet())
        assertTrue(placed.all { it.columns == 3 })
    }

    @Test
    fun `an unreadable class is left out of the placements`() {
        val good = occurrence("08:00", "09:00", "Buena")
        val bad = occurrence("--", "09:00", "Mala")
        val placed = placementsOf(listOf(bad, good), timeAxisOf(listOf(good))!!)
        assertEquals(listOf("Buena"), placed.map { it.occurrence.courseName })
    }

    @Test
    fun `a minute outside the axis has no offset`() {
        val axis = TimeAxis(14 * 60, 20 * 60)
        assertNull(axis.offsetOf(13 * 60 + 59))
        assertEquals(0, axis.offsetOf(14 * 60))
        assertEquals(135, axis.offsetOf(16 * 60 + 15))
        assertEquals(360, axis.offsetOf(20 * 60))
        assertNull(axis.offsetOf(20 * 60 + 1))
    }

    @Test
    fun `today opens at the time now when it is on the axis, else at the first class`() {
        val classes = listOf(occurrence("15:00", "16:00"), occurrence("18:00", "19:00"))
        val axis = timeAxisOf(classes)!!
        // The axis starts at 15:00, so 16:15 is 75 minutes down.
        assertEquals(75, focusMinute(axis, classes, isToday = true, nowMinute = 16 * 60 + 15))
        // Past the last class, or another day: the first class.
        assertEquals(0, focusMinute(axis, classes, isToday = true, nowMinute = 23 * 60))
        assertEquals(0, focusMinute(axis, classes, isToday = false, nowMinute = 16 * 60))
    }

    @Test
    fun `an empty day opens at the top, today or not`() {
        val axis = TimeAxis(14 * 60, 20 * 60)
        // Today, with the time now inside the axis but nothing to look at.
        assertEquals(0, focusMinute(axis, emptyList(), isToday = true, nowMinute = 16 * 60))
        assertEquals(0, focusMinute(axis, emptyList(), isToday = false, nowMinute = 16 * 60))
    }

    @Test
    fun `a day with no classes opens at the top`() {
        val axis = TimeAxis(14 * 60, 20 * 60)
        assertEquals(0, focusMinute(axis, emptyList(), isToday = false, nowMinute = 0))
        assertEquals(60, focusMinute(axis, listOf(occurrence("15:00", "16:00")), isToday = false, nowMinute = 0))
    }

    @Test
    fun `large text takes the list in place of the axis`() {
        assertTrue(usesAxis(1.0f))
        assertTrue(usesAxis(1.15f))
        assertFalse(usesAxis(1.3f))
        assertFalse(usesAxis(2.0f))
    }
}
