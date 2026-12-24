package co.edu.konradlorenz.kapp.data.schedule

import co.edu.konradlorenz.kapp.data.map.Building
import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.ui.home.DayState
import co.edu.konradlorenz.kapp.ui.home.dayOf
import kotlinx.coroutines.runBlocking
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response
import java.io.IOException
import java.time.LocalDate
import java.time.LocalTime

/**
 * The timetable of docs/api/schedule.openapi.yaml 2.0.0 as the app reads it: Inicio's next class,
 * the null room, the 404 that is a state and not an error, and the room on the map.
 */
class ScheduleTest {

    private fun occurrence(start: String, end: String, room: String? = "405", building: String? = "EC") =
        ClassOccurrence(
            sectionCode = "4127",
            sinuCode = "59035",
            pensumItemCode = "59035",
            courseName = "DESARROLLO DE APLICACIONES MÓVILES",
            group = "51",
            professor = "GÓMEZ RESTREPO LAURA MARCELA",
            startTime = start,
            endTime = end,
            blocks = 3,
            sede = "Sede Principal",
            buildingCode = building,
            room = room,
            color = "#539392",
        )

    private val day = listOf(
        occurrence("07:00", "09:15"),
        occurrence("10:00", "12:15", room = null),
        occurrence("18:15", "20:30"),
    )

    @Test
    fun `Inicio keeps a class with no room, and says so rather than hiding it`() {
        val state = dayOf(day, LocalTime.of(9, 30)) as DayState.Classes
        val next = (state.plan.focus as DayFocus.Upcoming).occurrence
        assertNull(next.room)
        assertNull(state.building)
    }

    @Test
    fun `Inicio's day says no classes only for a read that came back empty`() {
        assertEquals(DayState.NoClassesToday, dayOf(emptyList(), LocalTime.NOON))
        val done = dayOf(day, LocalTime.of(22, 0)) as DayState.Classes
        assertEquals(DayFocus.AllDone, done.plan.focus)
    }

    @Test
    fun `a class takes the pensum's name when the SINU code matches, and is never re-cased`() {
        val tic = occurrence("07:00", "09:15").copy(courseName = "TIC PARA LA GESTIÓN")
        val named = dayOf(listOf(tic), LocalTime.of(6, 0), mapOf("59035" to "TIC para la gestión")) as DayState.Classes
        assertEquals("TIC para la gestión", (named.plan.focus as DayFocus.Upcoming).occurrence.courseName)

        val unmatched = dayOf(listOf(tic), LocalTime.of(6, 0), mapOf("1" to "Otra")) as DayState.Classes
        assertEquals("TIC PARA LA GESTIÓN", (unmatched.plan.focus as DayFocus.Upcoming).occurrence.courseName)
    }

    @Test
    fun `404 is no timetable, anything else a failure`() = runBlocking {
        val api = FakeSchedule()
        val repository = ScheduleRepository(api, api)

        api.error = HttpException(Response.error<Any>(404, "".toResponseBody()))
        assertEquals(ScheduleResult.NoSchedule, repository.day(LocalDate.of(2026, 9, 21)))

        api.error = IOException("offline")
        assertEquals(ScheduleResult.Failed, repository.week(LocalDate.of(2026, 9, 21)))
    }

    @Test
    fun `a week read once is not read again`() = runBlocking {
        val api = FakeSchedule()
        val repository = ScheduleRepository(api, api)

        repository.week(LocalDate.of(2026, 9, 21))
        repository.week(LocalDate.of(2026, 9, 21))
        repository.week(LocalDate.of(2026, 9, 28))

        assertEquals(listOf("2026-09-21", "2026-09-28"), api.weeksAsked)
    }

    @Test
    fun `the room is asked for with its building, always`() = runBlocking {
        val api = FakeSchedule()
        val repository = ScheduleRepository(api, api)

        val space = repository.space("301", "BI")

        assertEquals(listOf("301" to "BI"), api.spacesAsked)
        assertEquals("Bienestar Institucional", (space as RoomLookup.Found).space.building.name)
    }

    @Test
    fun `a room the map answers 404 for is not on the map yet, not a failure`() = runBlocking {
        val api = FakeSchedule().apply { error = HttpException(Response.error<Any>(404, "".toResponseBody())) }
        assertEquals(RoomLookup.NotOnMap, ScheduleRepository(api, api).space("301", "BI"))
    }

    @Test
    fun `a room the map cannot be asked for is a failure, not a crash`() = runBlocking {
        val offline = FakeSchedule().apply { error = IOException("offline") }
        assertEquals(RoomLookup.Offline, ScheduleRepository(offline, offline).space("301", "BI"))

        val broken = FakeSchedule().apply { error = HttpException(Response.error<Any>(503, "".toResponseBody())) }
        assertEquals(RoomLookup.Failed, ScheduleRepository(broken, broken).space("301", "BI"))
    }

    @Test
    fun `a room is asked for once, by building and number`() = runBlocking {
        val api = FakeSchedule()
        val repository = ScheduleRepository(api, api)

        repository.space("405", "EC")
        repository.space("405", "EC")
        repository.space("405", "BI")

        assertEquals(listOf("405" to "EC", "405" to "BI"), api.spacesAsked)
    }

    @Test
    fun `a room not on the map is remembered too, a failure is asked again`() = runBlocking {
        val api = FakeSchedule()
        val repository = ScheduleRepository(api, api)

        api.error = HttpException(Response.error<Any>(404, "".toResponseBody()))
        repository.space("612", "EC")
        api.error = null
        assertEquals(RoomLookup.NotOnMap, repository.space("612", "EC"))

        api.error = IOException("offline")
        assertEquals(RoomLookup.Offline, repository.space("405", "EC"))
        api.error = null
        assertTrue(repository.space("405", "EC") is RoomLookup.Found)

        assertEquals(listOf("612" to "EC", "405" to "EC", "405" to "EC"), api.spacesAsked)
    }

    @Test
    fun `ending the session forgets the rooms`() = runBlocking {
        val api = FakeSchedule()
        val repository = ScheduleRepository(api, api)

        repository.space("405", "EC")
        repository.clear()
        repository.space("405", "EC")

        assertEquals(2, api.spacesAsked.size)
    }

    @Test
    fun `a class's building is the map's name for it, never a code`() = runBlocking {
        val api = FakeSchedule().apply { buildingName = "Edificio Central" }
        val building = ScheduleRepository(api, api).buildingOf(occurrence("18:15", "20:30", room = "612"))

        assertEquals("Edificio Central", building)
        assertFalse(building.orEmpty().contains("EC"))
    }

    @Test
    fun `a class whose room does not resolve has no building, and keeps its sede`() = runBlocking {
        val api = FakeSchedule()
        val repository = ScheduleRepository(api, api)

        assertNull(repository.buildingOf(occurrence("07:00", "09:15", room = null)))
        assertNull(repository.buildingOf(occurrence("07:00", "09:15", building = null)))
        assertTrue("nothing to ask the map", api.spacesAsked.isEmpty())

        api.error = HttpException(Response.error<Any>(404, "".toResponseBody()))
        assertNull(repository.buildingOf(occurrence("07:00", "09:15", room = "999")))
        api.error = IOException("offline")
        assertNull(repository.buildingOf(occurrence("07:00", "09:15", room = "998")))
    }

    @Test
    fun `Inicio's card shows the building once the room resolves, for that class only`() {
        val next = occurrence("18:15", "20:30")
        val shown = dayOf(listOf(next), LocalTime.of(17, 0), building = next to "Edificio Central") as DayState.Classes
        assertEquals("Edificio Central", shown.building)

        // The building of a class that is no longer the one on the card is not shown.
        val other = dayOf(day, LocalTime.of(17, 0), building = occurrence("07:00", "09:15") to "Edificio Central")
        assertNull((other as DayState.Classes).building)
    }

    @Test
    fun `the week runs Monday to Sunday, as the contract's keys do`() {
        assertEquals("MONDAY", WeekDays.first())
        assertEquals("SUNDAY", WeekDays.last())
        assertTrue(WeekDays.size == 7)
    }

    private class FakeSchedule : ScheduleApi, MapApi {
        var error: Exception? = null
        val weeksAsked = mutableListOf<String?>()
        val spacesAsked = mutableListOf<Pair<String, String>>()
        var buildingName = "Bienestar Institucional"

        override suspend fun mySchedule(): Schedule {
            error?.let { throw it }
            return Schedule("20262", "506", "1015", 8, true, "TEST", "2026-10-05T14:32:11Z", emptyList())
        }

        override suspend fun myDay(date: String): List<ClassOccurrence> {
            error?.let { throw it }
            return emptyList()
        }

        override suspend fun myWeek(date: String?): WeekAgenda {
            error?.let { throw it }
            weeksAsked += date
            return WeekAgenda(date.orEmpty(), date.orEmpty(), WeekDays.associateWith { emptyList() })
        }

        override suspend fun buildings(): List<Building> = error("not used here")

        override suspend fun floor(building: String, floor: String, etag: String?): Response<FloorPlan> =
            error("not used here")

        override suspend fun space(room: String, buildingCode: String): SpaceDetail {
            spacesAsked += room to buildingCode
            error?.let { throw it }
            return SpaceDetail(
                code = room,
                floor = SpaceFloor("P3", "Piso 3", 3.0),
                building = SpaceBuilding(buildingCode, buildingName),
            )
        }
    }
}
