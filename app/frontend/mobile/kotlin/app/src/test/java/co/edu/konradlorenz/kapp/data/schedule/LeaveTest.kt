package co.edu.konradlorenz.kapp.data.schedule

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** When to leave (#301): said only with a previous class in another building and a walk from the map, and always as an estimate. */
class LeaveTest {

    private fun c(code: String, start: String, end: String, building: String? = "EC", room: String? = "101") = ClassOccurrence(
        sectionCode = code, sinuCode = code, courseName = "C$code", group = "1", professor = "",
        startTime = start, endTime = end, blocks = 2, sede = "Sede", buildingCode = building, room = room, color = "#539392",
    )

    private val first = c("1", "07:00", "09:00", building = "BI")
    private val second = c("2", "10:00", "12:00", building = "EC", room = "405")

    @Test
    fun `no class before says nothing`() {
        assertNull(previousInOtherBuilding(listOf(second), second))
        assertNull(previousInOtherBuilding(listOf(first, second), first))
    }

    @Test
    fun `the same building says nothing`() {
        val sameBuilding = c("1", "07:00", "09:00", building = "EC")
        assertNull(previousInOtherBuilding(listOf(sameBuilding, second), second))
    }

    @Test
    fun `another building is found, and only the class right before counts`() {
        assertEquals(first, previousInOtherBuilding(listOf(first, second), second))
        val between = c("3", "09:15", "09:45", building = "EC")
        // The one right before is in the same building as the target: nothing to walk.
        assertNull(previousInOtherBuilding(listOf(first, between, second), second))
    }

    @Test
    fun `a class hours before says nothing, since nobody knows the person stayed there`() {
        val late = c("2", "10:31", "12:00", building = "EC", room = "405")
        assertNull(previousInOtherBuilding(listOf(first, late), late))
        val atTheLimit = c("2", "10:30", "12:00", building = "EC", room = "405")
        assertEquals(first, previousInOtherBuilding(listOf(first, atTheLimit), atTheLimit))
    }

    @Test
    fun `a class with no building says nothing, since another building is not known`() {
        assertNull(previousInOtherBuilding(listOf(c("1", "07:00", "09:00", building = null), second), second))
        assertNull(previousInOtherBuilding(listOf(first, c("2", "10:00", "12:00", building = null)), c("2", "10:00", "12:00", building = null)))
    }

    @Test
    fun `leave is the start minus the walk, as an estimate`() {
        val advice = leaveAdvice(first, second, walkMinutes = 6, nowMinute = 8 * 60) as LeaveAdvice.At

        assertEquals(9 * 60 + 54, advice.minute)
        assertEquals("Sal antes de las 9:54: son unos 6 min a pie hasta el edificio, sin contar el trayecto adentro.", leaveText(advice))
    }

    @Test
    fun `less time between classes than the walk is said as it is`() {
        val tight = c("2", "09:10", "11:00", building = "EC", room = "405")
        val advice = leaveAdvice(first, tight, walkMinutes = 15, nowMinute = 8 * 60) as LeaveAdvice.NotEnoughTime

        assertEquals(10, advice.gapMinutes)
        assertEquals("Entre las dos clases hay 10 min y solo caminar hasta el otro edificio toma unos 15 min: es probable que llegues tarde.", leaveText(advice))
    }

    @Test
    fun `a walk exactly as long as the gap still gives a time to leave`() {
        val advice = leaveAdvice(first, c("2", "09:10", "11:00"), walkMinutes = 10, nowMinute = 8 * 60) as LeaveAdvice.At
        assertEquals(9 * 60, advice.minute)
    }

    @Test
    fun `once the time to leave has passed nothing is said`() {
        assertNull(leaveAdvice(first, second, walkMinutes = 6, nowMinute = 9 * 60 + 54))
        assertNull(leaveAdvice(first, second, walkMinutes = 6, nowMinute = 9 * 60 + 58))
    }

    @Test
    fun `a time that is not a time says nothing`() {
        assertNull(leaveAdvice(first.copy(endTime = "soon"), second, 6, 0))
    }

    private val walks = mapOf("BI>EC/405" to 15)

    @Test
    fun `a walk longer than the gap warns on the class that follows`() {
        val tight = c("2", "09:10", "11:00", building = "EC", room = "405")
        val warnings = walkWarnings(listOf(first, tight), walks)

        assertEquals(listOf(WalkWarning(tight, LeaveAdvice.NotEnoughTime(10, 15))), warnings)
    }

    @Test
    fun `today, a class that already started gets no warning`() {
        val tight = c("2", "09:10", "11:00", building = "EC", room = "405")
        // 09:00 is the minute 540, 09:10 is 550.
        assertEquals(1, walkWarnings(listOf(first, tight), walks, nowMinute = 545).size)
        assertEquals(emptyList<WalkWarning>(), walkWarnings(listOf(first, tight), walks, nowMinute = 550))
        assertEquals(emptyList<WalkWarning>(), walkWarnings(listOf(first, tight), walks, nowMinute = 600))
    }

    @Test
    fun `a gap as long or longer than the walk says nothing, since the way inside is not known`() {
        assertEquals(emptyList<WalkWarning>(), walkWarnings(listOf(first, c("2", "09:15", "11:00", building = "EC", room = "405")), walks))
        assertEquals(emptyList<WalkWarning>(), walkWarnings(listOf(first, second), walks))
    }

    @Test
    fun `no walk read, no previous class, the same building or no room say nothing`() {
        val tight = c("2", "09:10", "11:00", building = "EC", room = "405")
        assertEquals(emptyList<WalkWarning>(), walkWarnings(listOf(first, tight), emptyMap()))
        assertEquals(emptyList<WalkWarning>(), walkWarnings(listOf(tight), walks))
        assertEquals(emptyList<WalkWarning>(), walkWarnings(listOf(first.copy(buildingCode = "EC"), tight), walks))
        assertEquals(emptyList<WalkWarning>(), walkWarnings(listOf(first, tight.copy(room = null)), walks))
        assertNull(walkKey(first, tight.copy(room = null)))
    }

    @Test
    fun `the same two buildings and room share one walk on any day`() {
        assertEquals("BI>EC/405", walkKey(first, second))
        assertEquals(walkKey(first, second), walkKey(first.copy(sectionCode = "9"), second.copy(sectionCode = "8")))
    }
}
