package co.edu.konradlorenz.kapp.data.schedule

import co.edu.konradlorenz.kapp.data.map.Building
import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.data.map.FloorRepository
import co.edu.konradlorenz.kapp.data.map.FloorSpace
import co.edu.konradlorenz.kapp.data.map.MapPoint
import kotlinx.coroutines.runBlocking
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response
import java.io.IOException

/**
 * "Cómo llegar" (#298): every case the class's room can be in ends in a state of its own, and the
 * unknown ones never name a place the map did not give.
 */
class RoomDirectionsTest {

    private val square = listOf(MapPoint(0, 0), MapPoint(10, 0), MapPoint(10, 10), MapPoint(0, 10))

    private fun ref(room: String? = "405", building: String? = "EC") =
        ClassRef("COURSE", "18:15", "20:30", "Sede Principal", building, room, "PROFESSOR", "51")

    private fun loader(api: FakeMap) = RoomDirectionsLoader(ScheduleRepository(FakeSchedule(), api), api, FloorRepository(api))

    @Test
    fun `a room drawn on its floor opens that floor with the room named`() = runBlocking {
        val api = FakeMap(shape = square)

        val result = loader(api).load(ref()) as RoomDirections.Placed

        assertEquals("405", result.place.spaceCode)
        assertEquals("Edificio Central", result.place.buildingName)
        assertEquals("Cra. 9 Bis # 62-43", result.place.address)
        assertEquals("Piso 4", result.place.floorName)
        assertEquals("Ala central", result.place.wing)
        assertEquals(listOf("EC" to "P4"), api.floorsAsked)
        assertEquals("P4", result.plan?.code)
    }

    @Test
    fun `a room with a door number is headed by it`() = runBlocking {
        val place = (loader(FakeMap()).load(ref()) as RoomDirections.Unplaced).place
        assertEquals("405", place.doorCode)
    }

    @Test
    fun `a room with no door number is headed by its name, never by its internal code`() = runBlocking {
        val place = (loader(FakeMap(doorCode = null, name = "Sala de cómputo 1")).load(ref("P2-SALA-1"))
            as RoomDirections.Unplaced).place
        assertNull(place.doorCode)
        assertEquals("Sala de cómputo 1", place.title)
    }

    @Test
    fun `with neither door number nor name the card says what the timetable says`() = runBlocking {
        val place = (loader(FakeMap(doorCode = null, name = null)).load(ref("P2-SALA-1")) as RoomDirections.Unplaced).place
        assertNull(place.doorCode)
        assertEquals("P2-SALA-1", place.title)
    }

    @Test
    fun `a room known but not drawn is its own answer, with its floor and nothing selected`() = runBlocking {
        val result = loader(FakeMap(shape = emptyList())).load(ref())

        result as RoomDirections.Unplaced
        assertEquals("Edificio Central", result.place.buildingName)
        assertEquals("Cra. 9 Bis # 62-43", result.place.address)
        assertEquals("Piso 4", result.place.floorName)
        assertEquals("Ala central", result.place.wing)
        assertEquals("P4", result.plan?.code)
    }

    @Test
    fun `a shape with fewer than three corners is not a drawing`() = runBlocking {
        assertTrue(loader(FakeMap(shape = square.take(2))).load(ref()) is RoomDirections.Unplaced)
    }

    @Test
    fun `no wing is said when the room has none or the building does not name it`() = runBlocking {
        assertNull((loader(FakeMap(wing = null)).load(ref()) as RoomDirections.Unplaced).place.wing)
        assertNull((loader(FakeMap(wing = "X")).load(ref()) as RoomDirections.Unplaced).place.wing)
    }

    @Test
    fun `no address is said when the building has none`() = runBlocking {
        assertNull((loader(FakeMap(address = null)).load(ref()) as RoomDirections.Unplaced).place.address)
    }

    @Test
    fun `the buildings that were not readable do not keep the card from opening`() = runBlocking {
        val api = FakeMap().apply { buildingsError = IOException("offline") }

        val result = loader(api).load(ref()) as RoomDirections.Unplaced

        assertNull(result.place.address)
        assertEquals("Edificio Central", result.place.buildingName)
    }

    @Test
    fun `a floor that cannot be read leaves the card, not an error`() = runBlocking {
        val api = FakeMap(shape = square).apply { floorError = IOException("offline") }

        val result = loader(api).load(ref()) as RoomDirections.Placed

        assertNull(result.plan)
        assertEquals("Piso 4", result.place.floorName)
    }

    @Test
    fun `a room the map answers 404 for is not on the map`() = runBlocking {
        val api = FakeMap().apply { spaceError = HttpException(Response.error<Any>(404, "".toResponseBody())) }
        assertEquals(RoomDirections.NotOnMap, loader(api).load(ref()))
        assertTrue(api.floorsAsked.isEmpty())
    }

    @Test
    fun `a class with no room says so without asking the map`() = runBlocking {
        val api = FakeMap()
        assertEquals(RoomDirections.NoRoom, loader(api).load(ref(room = null)))
        assertTrue(api.spacesAsked.isEmpty())
    }

    @Test
    fun `a room with no building is not asked for either, since room numbers repeat`() = runBlocking {
        val api = FakeMap()
        assertEquals(RoomDirections.NoBuilding, loader(api).load(ref(building = null)))
        assertTrue(api.spacesAsked.isEmpty())
    }

    @Test
    fun `no network is its own answer, and asking again once there is one works`() = runBlocking {
        val api = FakeMap().apply { spaceError = IOException("offline") }
        val loader = loader(api)
        assertEquals(RoomDirections.Offline, loader.load(ref()))

        api.spaceError = null
        assertTrue(loader.load(ref()) is RoomDirections.Unplaced)
    }

    @Test
    fun `a map that answers with an error is a failure, not no network`() = runBlocking {
        val api = FakeMap().apply { spaceError = HttpException(Response.error<Any>(503, "".toResponseBody())) }
        assertEquals(RoomDirections.Failed, loader(api).load(ref()))
    }

    @Test
    fun `a search result opens the same answer as the class whose room it is`() = runBlocking {
        val api = FakeMap(shape = square)
        val loader = loader(api)
        assertEquals(loader.load(ref()), loader.load("405", "EC"))
        assertEquals(RoomDirections.NotOnMap, loader(FakeMap().apply {
            spaceError = HttpException(Response.error<Any>(404, "".toResponseBody()))
        }).load("999", "EC"))
    }

    @Test
    fun `a class turns into the text the timetable has`() {
        val occurrence = ClassOccurrence(
            "4127", "59035", null, "COURSE", "51", "PROFESSOR", "18:15", "20:30", 3, "Sede Principal", "EC", "405", "#539392",
        )
        assertEquals(ref(), occurrence.ref())
    }

    private class FakeSchedule : ScheduleApi {
        override suspend fun mySchedule(): Schedule = error("not used")
        override suspend fun myDay(date: String): List<ClassOccurrence> = error("not used")
        override suspend fun myWeek(date: String?): WeekAgenda = error("not used")
    }

    private class FakeMap(
        private val shape: List<MapPoint> = emptyList(),
        private val wing: String? = "C",
        private val address: String? = "Cra. 9 Bis # 62-43",
        private val doorCode: String? = "405",
        private val name: String? = "Aula 405",
    ) : MapApi {
        var spaceError: Exception? = null
        var buildingsError: Exception? = null
        var floorError: Exception? = null
        val spacesAsked = mutableListOf<Pair<String, String>>()
        val floorsAsked = mutableListOf<Pair<String, String>>()

        override suspend fun buildings(): List<Building> {
            buildingsError?.let { throw it }
            return listOf(Building("EC", "Edificio Central", "Sede Principal", address))
        }

        override suspend fun floor(building: String, floor: String, etag: String?): Response<FloorPlan> {
            floorsAsked += building to floor
            floorError?.let { throw it }
            val space = FloorSpace("405", "Aula 405", "CLASSROOM", shape = shape)
            return Response.success(FloorPlan(floor, 4.0, "Piso 4", 100, 100, spaces = listOf(space)))
        }

        override suspend fun space(room: String, buildingCode: String): SpaceDetail {
            spacesAsked += room to buildingCode
            spaceError?.let { throw it }
            return SpaceDetail(
                code = room,
                doorCode = doorCode,
                name = name,
                wing = wing,
                shape = shape,
                floor = SpaceFloor("P4", "Piso 4", 4.0),
                building = SpaceBuilding(
                    buildingCode,
                    "Edificio Central",
                    "Sede Principal",
                    wings = listOf(SpaceWing("C", "Ala central"), SpaceWing("N", "Ala norte")),
                ),
            )
        }
    }
}
