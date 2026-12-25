package co.edu.konradlorenz.kapp.ui.home

import co.edu.konradlorenz.kapp.data.map.Building
import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.DayFocus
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
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response
import java.time.LocalDate
import java.time.LocalTime

/**
 * Inicio's day at the edges of what it knows: the date changing under a running process, the card
 * moving on to the next class, and a week that answers 404.
 */
class HomeDayTest {

    private fun occurrence(code: String, start: String, end: String, room: String) = ClassOccurrence(
        sectionCode = code,
        sinuCode = code,
        pensumItemCode = null,
        courseName = "C$code",
        group = "1",
        professor = "",
        startTime = start,
        endTime = end,
        blocks = 2,
        sede = "Sede Principal",
        buildingCode = "EC",
        room = room,
        color = "#539392",
    )

    private val monday = LocalDate.of(2026, 12, 21)

    private class Fake : ScheduleApi, MapApi {
        val days = mutableMapOf<String, List<ClassOccurrence>>()
        val daysAsked = mutableListOf<String>()
        val roomsAsked = mutableListOf<String>()
        val names = mutableMapOf<String, String>()
        var spaceFails = false
        var weeks: (String?) -> WeekAgenda = { WeekAgenda(it.orEmpty(), it.orEmpty(), WeekDays.associateWith { emptyList() }) }
        override suspend fun mySchedule(): Schedule = error("not used")
        override suspend fun myDay(date: String): List<ClassOccurrence> {
            daysAsked += date
            return days[date].orEmpty()
        }
        override suspend fun myWeek(date: String?): WeekAgenda = weeks(date)
        override suspend fun buildings(): List<Building> = error("not used")
        override suspend fun floor(building: String, floor: String, etag: String?): Response<FloorPlan> = error("not used")
        override suspend fun space(room: String, buildingCode: String): SpaceDetail {
            roomsAsked += room
            if (spaceFails) throw java.io.IOException("offline")
            return SpaceDetail(
                code = room,
                name = names[room],
                floor = SpaceFloor("P1", "Piso 1", 1.0),
                building = SpaceBuilding(buildingCode, "Edificio $room"),
            )
        }
    }

    private fun homeDay(api: Fake, today: () -> LocalDate, now: () -> LocalTime) =
        HomeDay(ScheduleRepository(api, api), today, now, CoroutineScope(Dispatchers.Unconfined)) {}

    @Test
    fun `the next day reads the day again and keeps no class of yesterday`() {
        val api = Fake()
        api.days["2026-12-21"] = listOf(occurrence("1", "07:00", "09:00", "101"))
        api.days["2026-12-22"] = emptyList()
        var date = monday
        var time = LocalTime.of(23, 50)
        val home = homeDay(api, { date }, { time })

        home.load()
        assertEquals(DayFocus.AllDone, (home.day as DayState.Classes).plan.focus)

        date = monday.plusDays(1)
        time = LocalTime.of(0, 5)
        home.refresh()

        // Tuesday has nothing: yesterday's class is gone, and the day was read for the new date.
        assertEquals(DayState.NoClassesToday, home.day)
        assertEquals(listOf("2026-12-21", "2026-12-22"), api.daysAsked)
    }

    @Test
    fun `a room SINU wrote as a code gets the name the map gives, and a plain number does not`() {
        val api = Fake()
        api.days["2026-12-21"] = listOf(
            occurrence("1", "07:00", "09:00", "P2-SALA-COMPUTO-1"),
            occurrence("2", "10:00", "12:00", "405"),
        )
        api.names["P2-SALA-COMPUTO-1"] = "Sala de cómputo 1"
        api.names["405"] = "Salón 405"
        val home = homeDay(api, { monday }, { LocalTime.of(6, 0) })

        home.load()

        assertEquals(mapOf("EC/P2-SALA-COMPUTO-1" to "Sala de cómputo 1"), (home.day as DayState.Classes).roomNames)
        // Only the code is asked of the map: the door number says what it says.
        assertEquals(listOf("P2-SALA-COMPUTO-1"), api.roomsAsked.filter { it.contains('-') || it == "405" })
    }

    @Test
    fun `a network failure asking the room name is asked again at the next refresh`() {
        val api = Fake()
        api.days["2026-12-21"] = listOf(occurrence("1", "07:00", "09:00", "P2-SALA-COMPUTO-1"))
        api.names["P2-SALA-COMPUTO-1"] = "Sala de cómputo 1"
        api.spaceFails = true
        val home = homeDay(api, { monday }, { LocalTime.of(6, 0) })

        home.load()
        assertEquals(emptyMap<String, String>(), (home.day as DayState.Classes).roomNames)

        api.spaceFails = false
        home.refresh()

        assertEquals(mapOf("EC/P2-SALA-COMPUTO-1" to "Sala de cómputo 1"), (home.day as DayState.Classes).roomNames)
    }

    @Test
    fun `within the same day refresh only draws again`() {
        val api = Fake()
        api.days["2026-12-21"] = listOf(occurrence("1", "07:00", "09:00", "101"))
        var time = LocalTime.of(6, 0)
        val home = homeDay(api, { monday }, { time })
        home.load()
        assertEquals(60, ((home.day as DayState.Classes).plan.focus as DayFocus.Upcoming).startsInMinutes)

        time = LocalTime.of(6, 30)
        home.refresh()

        assertEquals(30, ((home.day as DayState.Classes).plan.focus as DayFocus.Upcoming).startsInMinutes)
        assertEquals(1, api.daysAsked.size)
    }

    @Test
    fun `the building is asked again when the card moves to the next class`() {
        val api = Fake()
        api.days["2026-12-21"] = listOf(
            occurrence("1", "07:00", "09:00", "101"),
            occurrence("2", "10:00", "12:00", "202"),
        )
        var time = LocalTime.of(6, 0)
        val home = homeDay(api, { monday }, { time })
        home.load()
        assertEquals("Edificio 101", (home.day as DayState.Classes).building)

        time = LocalTime.of(9, 30)
        home.refresh()

        assertEquals(listOf("101", "202"), api.roomsAsked)
        assertEquals("Edificio 202", (home.day as DayState.Classes).building)
    }

    @Test
    fun `a next week that answers 404 has no classes, a failure is unknown`() {
        val api = Fake()
        api.days["2026-12-21"] = listOf(occurrence("1", "07:00", "09:00", "101"))
        api.weeks = { date ->
            if (date == "2026-12-21") WeekAgenda("2026-12-21", "2026-12-27", WeekDays.associateWith { emptyList() })
            else throw HttpException(Response.error<Any>(404, "".toResponseBody()))
        }
        val home = homeDay(api, { monday }, { LocalTime.NOON })
        home.load()
        assertEquals(UpcomingState.None, home.upcoming)

        api.weeks = { date ->
            if (date == "2026-12-21") WeekAgenda("2026-12-21", "2026-12-27", WeekDays.associateWith { emptyList() })
            else throw java.io.IOException("offline")
        }
        val again = homeDay(api, { monday }, { LocalTime.NOON })
        again.load()
        assertEquals(UpcomingState.Unknown, again.upcoming)
        assertTrue(again.day is DayState.Classes)
    }
}
