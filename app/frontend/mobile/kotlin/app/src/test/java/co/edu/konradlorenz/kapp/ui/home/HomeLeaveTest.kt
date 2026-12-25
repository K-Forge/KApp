package co.edu.konradlorenz.kapp.ui.home

import co.edu.konradlorenz.kapp.data.map.Building
import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.LeaveAdvice
import co.edu.konradlorenz.kapp.data.schedule.MapApi
import co.edu.konradlorenz.kapp.data.schedule.Schedule
import co.edu.konradlorenz.kapp.data.schedule.ScheduleApi
import co.edu.konradlorenz.kapp.data.schedule.ScheduleRepository
import co.edu.konradlorenz.kapp.data.schedule.SpaceBuilding
import co.edu.konradlorenz.kapp.data.schedule.SpaceDetail
import co.edu.konradlorenz.kapp.data.schedule.SpaceFloor
import co.edu.konradlorenz.kapp.data.schedule.WeekAgenda
import co.edu.konradlorenz.kapp.data.schedule.WeekDays
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import retrofit2.Response
import java.time.LocalDate
import java.time.LocalTime

/**
 * When to leave on Inicio's card (#301): it is asked of the map only when it can be said, and drawn
 * only while the class it belongs to is the one coming.
 */
class HomeLeaveTest {

    private fun c(code: String, start: String, end: String, building: String? = "EC", room: String? = "101") = ClassOccurrence(
        sectionCode = code, sinuCode = code, courseName = "C$code", group = "1", professor = "",
        startTime = start, endTime = end, blocks = 2, sede = "Sede", buildingCode = building, room = room, color = "#539392",
    )

    private val first = c("1", "07:00", "09:00", building = "BI")
    private val second = c("2", "10:00", "12:00", building = "EC", room = "405")

    private fun leaveOf(state: DayState) = (state as DayState.Classes).leave

    @Test
    fun `the card says when to leave while the class is coming`() {
        val state = dayOf(listOf(first, second), LocalTime.of(9, 10), walk = second to 6)

        assertEquals(LeaveAdvice.At(9 * 60 + 54, 6), leaveOf(state))
    }

    @Test
    fun `without a walk from the map nothing is said`() {
        assertNull(leaveOf(dayOf(listOf(first, second), LocalTime.of(9, 10), walk = null)))
    }

    @Test
    fun `a walk read for another class is not drawn on this one`() {
        assertNull(leaveOf(dayOf(listOf(first, second), LocalTime.of(9, 10), walk = first to 6)))
    }

    @Test
    fun `while a class is under way there is nothing to leave for`() {
        assertNull(leaveOf(dayOf(listOf(first, second), LocalTime.of(10, 30), walk = second to 6)))
    }

    @Test
    fun `a gap shorter than the walk is Horario's warning, not a time to leave on the card`() {
        val tight = c("2", "09:10", "11:00", building = "EC", room = "405")

        assertNull(leaveOf(dayOf(listOf(first, tight), LocalTime.of(9, 5), walk = tight to 15)))
    }

    private class Fake(private val classes: List<ClassOccurrence>) : ScheduleApi, MapApi {
        override suspend fun mySchedule(): Schedule = error("not used")
        override suspend fun myDay(date: String) = classes
        override suspend fun myWeek(date: String?) = WeekAgenda(date.orEmpty(), date.orEmpty(), WeekDays.associateWith { emptyList() })
        override suspend fun buildings(): List<Building> = error("not used")
        override suspend fun floor(building: String, floor: String, etag: String?): Response<FloorPlan> = error("not used")
        override suspend fun space(room: String, buildingCode: String) =
            SpaceDetail(room, floor = SpaceFloor("P1", "Piso 1", 1.0), building = SpaceBuilding(buildingCode, "Edificio $room"))
    }

    private fun asked(classes: List<ClassOccurrence>, answer: Int?): List<Pair<String, String>> {
        val api = Fake(classes)
        val asked = mutableListOf<Pair<String, String>>()
        val home = HomeDay(
            ScheduleRepository(api, api), { LocalDate.of(2026, 12, 21) }, { LocalTime.of(9, 10) },
            CoroutineScope(Dispatchers.Unconfined),
            { previous, target -> asked += previous.sectionCode to target.sectionCode; answer },
        ) {}
        home.load()
        return asked
    }

    @Test
    fun `the map is asked only for a class coming after one in another building`() {
        assertEquals(listOf("1" to "2"), asked(listOf(first, second), 6))
        assertEquals(emptyList<Pair<String, String>>(), asked(listOf(second), 6))
        assertEquals(emptyList<Pair<String, String>>(), asked(listOf(first.copy(buildingCode = "EC"), second), 6))
        assertEquals(emptyList<Pair<String, String>>(), asked(listOf(first.copy(buildingCode = null), second), 6))
    }

    @Test
    fun `the day shows the leave advice once the walk is known, and nothing when it is not`() {
        val api = Fake(listOf(first, second))
        fun home(answer: Int?) = HomeDay(
            ScheduleRepository(api, api), { LocalDate.of(2026, 12, 21) }, { LocalTime.of(9, 10) },
            CoroutineScope(Dispatchers.Unconfined), { _, _ -> answer },
        ) {}.also { it.load() }

        assertEquals(LeaveAdvice.At(9 * 60 + 54, 6), leaveOf(home(6).day))
        assertNull(leaveOf(home(null).day))
    }
}
