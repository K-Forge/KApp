package co.edu.konradlorenz.kapp.data.map

import co.edu.konradlorenz.kapp.data.schedule.MapApi
import co.edu.konradlorenz.kapp.data.schedule.SpaceDetail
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

/**
 * The search (#302): a result is named by its building and floor, never by an internal code, says
 * whether the plan draws it, and every way the request can end is its own answer.
 */
class CampusSearchTest {

    private val square = listOf(MapPoint(0, 0), MapPoint(10, 0), MapPoint(10, 10), MapPoint(0, 10))

    private fun hit(code: String, shape: List<MapPoint> = emptyList(), bounds: MapBounds? = null, building: String = "EC") =
        SpaceHit(code, "405", "Aula 405", "CLASSROOM", "Aula", building, "P4", shape, bounds)

    private fun search(api: FakeSearch, map: FakeMap = FakeMap()) = CampusSearch(api, map)

    @Test
    fun `a result is named by its building and floor, never by their codes`() = runBlocking {
        val found = search(FakeSearch(listOf(hit("EC-405")))).search("aula", null) as SearchOutcome.Found

        val result = found.results.single()
        assertEquals("Edificio Central", result.buildingName)
        assertEquals("Piso 4", result.floorName)
        assertEquals("405", result.doorCode)
        assertEquals("Aula 405", result.name)
        assertEquals("EC-405", result.code)
    }

    @Test
    fun `a building the list does not have is said by the code the buildings list shows`() = runBlocking {
        val found = search(FakeSearch(listOf(hit("X-1", building = "ZZ")))).search("aula", null) as SearchOutcome.Found
        assertEquals("ZZ", found.results.single().buildingName)
        assertEquals("P4", found.results.single().floorName)
    }

    @Test
    fun `buildings that cannot be read do not keep the results from showing`() = runBlocking {
        val map = FakeMap().apply { error = IOException("offline") }
        val found = search(FakeSearch(listOf(hit("EC-405"))), map).search("aula", null) as SearchOutcome.Found
        assertEquals(1, found.results.size)

        // And the next search asks for them again, since a failure is not kept.
        map.error = null
        val again = search(FakeSearch(listOf(hit("EC-405"))), map).search("aula", null) as SearchOutcome.Found
        assertEquals("Edificio Central", again.results.single().buildingName)
    }

    @Test
    fun `the buildings are read once however many searches there are`() = runBlocking {
        val map = FakeMap()
        val searcher = search(FakeSearch(listOf(hit("EC-405"))), map)
        searcher.search("aula", null)
        searcher.search("sala", null)
        assertEquals(1, map.buildingsAsked)
    }

    @Test
    fun `a space with a shape or only a bounding box is on the plan, one with neither is not`() = runBlocking {
        val api = FakeSearch(
            listOf(
                hit("A", shape = square),
                hit("B", bounds = MapBounds(0, 0, 10, 10)),
                hit("C"),
                hit("D", shape = square.take(2)),
            ),
        )
        val found = search(api).search("aula", null) as SearchOutcome.Found
        assertEquals(listOf(true, true, false, false), found.results.map { it.placed })
    }

    @Test
    fun `an empty page is an answer, not a failure`() = runBlocking {
        val found = search(FakeSearch(emptyList())).search("sistem", null) as SearchOutcome.Found
        assertTrue(found.results.isEmpty())
        assertEquals(0, found.total)
        assertFalse(found.hasMore)
    }

    @Test
    fun `the asked page, the type and the size travel to the API, and an unfinished one says there is more`() = runBlocking {
        val api = FakeSearch(List(45) { hit("S$it") })

        val second = search(api).search(null, "RESTROOM", page = 1) as SearchOutcome.Found

        assertEquals(listOf(Triple<String?, String?, Int>(null, "RESTROOM", 1)), api.asked)
        assertEquals(45, second.total)
        assertEquals(CampusSearch.PAGE_SIZE, second.results.size)
        assertTrue(second.hasMore)
        assertFalse((search(api).search(null, "RESTROOM", page = 2) as SearchOutcome.Found).hasMore)
    }

    @Test
    fun `no network and an error from the server are different answers`() = runBlocking {
        assertEquals(SearchOutcome.Offline, search(FakeSearch(emptyList()).apply { error = IOException("offline") }).search("aula", null))
        assertEquals(
            SearchOutcome.Failed,
            search(FakeSearch(emptyList()).apply { error = HttpException(Response.error<Any>(503, "".toResponseBody())) })
                .search("aula", null),
        )
    }

    @Test
    fun `the catalogue that cannot be read is no shortcuts, not an error`() = runBlocking {
        assertNull(search(FakeSearch(emptyList()).apply { typesError = IOException("offline") }).types())
        assertEquals(2, search(FakeSearch(emptyList())).types()?.size)
    }

    @Test
    fun `what was typed is trimmed, and under two characters it is not asked`() {
        assertEquals("sala de sistemas", CampusSearch.normalise("  sala   de sistemas "))
        assertNull(CampusSearch.normalise("a"))
        assertNull(CampusSearch.normalise("  a "))
        assertEquals("40", CampusSearch.normalise("40"))
    }

    private class FakeSearch(private val all: List<SpaceHit>) : SearchApi {
        var error: Exception? = null
        var typesError: Exception? = null
        val asked = mutableListOf<Triple<String?, String?, Int>>()

        override suspend fun search(q: String?, type: String?, page: Int, size: Int): SpacePage {
            asked += Triple(q, type, page)
            error?.let { throw it }
            val from = (page * size).coerceAtMost(all.size)
            val to = (from + size).coerceAtMost(all.size)
            return SpacePage(all.subList(from, to), page, all.size, last = to >= all.size)
        }

        override suspend fun spaceTypes(): List<SpaceType> {
            typesError?.let { throw it }
            return listOf(SpaceType("RESTROOM", "Baño", "FACILITIES"), SpaceType("CLASSROOM", "Aula", "TEACHING"))
        }
    }

    private class FakeMap : MapApi {
        var error: Exception? = null
        var buildingsAsked = 0

        override suspend fun buildings(): List<Building> {
            buildingsAsked++
            error?.let { throw it }
            return listOf(Building("EC", "Edificio Central", "Sede Principal", floors = listOf(BuildingFloor("P4", "Piso 4", 4.0))))
        }

        override suspend fun floor(building: String, floor: String, etag: String?): Response<FloorPlan> = error("not used")
        override suspend fun space(room: String, buildingCode: String): SpaceDetail = error("not used")
    }
}
