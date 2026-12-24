package co.edu.konradlorenz.kapp.ui.map.search

import co.edu.konradlorenz.kapp.data.map.Building
import co.edu.konradlorenz.kapp.data.map.BuildingFloor
import co.edu.konradlorenz.kapp.data.map.CampusSearch
import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.data.map.SearchApi
import co.edu.konradlorenz.kapp.data.map.SpaceHit
import co.edu.konradlorenz.kapp.data.map.SpacePage
import co.edu.konradlorenz.kapp.data.map.SpaceType
import co.edu.konradlorenz.kapp.data.schedule.MapApi
import co.edu.konradlorenz.kapp.data.schedule.SpaceDetail
import java.io.IOException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.Response

/**
 * What the person feels of the search (#302): nothing is asked before they stop typing or with one
 * character, the older request never overwrites the newer, and every ending has its own state.
 */
class CampusSearchControllerTest {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val api = FakeSearch()
    private val controller = CampusSearchController(scope, CampusSearch(api, FakeMap()), pause = 40)

    @After
    fun stop() = scope.cancel()

    private suspend fun settled(): SearchState {
        withTimeout(5_000) {
            while (controller.state == SearchState.Loading) delay(5)
        }
        return controller.state
    }

    private fun results(): SearchState.Results = runBlocking { settled() } as SearchState.Results

    @Test
    fun `nothing typed asks nothing and shows the buildings`() {
        assertEquals(SearchState.Idle, controller.state)
        controller.onQuery("   ")
        assertEquals(SearchState.Idle, controller.state)
        assertTrue(api.asked.isEmpty())
    }

    @Test
    fun `one character is said to be too short and is not asked`() = runBlocking {
        controller.onQuery("a")
        delay(150)
        assertEquals(SearchState.TooShort, controller.state)
        assertTrue(api.asked.isEmpty())
    }

    @Test
    fun `typing quickly asks once, with the whole word`() = runBlocking {
        "cafeteria".forEachIndexed { i, _ ->
            controller.onQuery("cafeteria".take(i + 1))
            delay(5)
        }
        results()
        assertEquals(listOf<Pair<String?, String?>>("cafeteria" to null), api.asked.map { it.first to it.second })
    }

    @Test
    fun `an older answer never replaces a newer one`() = runBlocking {
        api.slow["lenta"] = 400
        controller.onQuery("lenta")
        delay(120) // past the pause: the slow request is on its way
        controller.onQuery("rapida")
        val state = results()
        delay(500)

        assertEquals(state, controller.state)
        assertEquals("rapida", (controller.state as SearchState.Results).items.first().name)
    }

    @Test
    fun `a shortcut asks at once, by its type, and turning it off goes back to the buildings`() = runBlocking {
        controller.toggle("RESTROOM")
        val state = results()
        assertEquals("RESTROOM", api.asked.single().second)
        assertEquals(null, api.asked.single().first)
        assertTrue(state.items.isNotEmpty())

        controller.toggle("RESTROOM")
        assertEquals(SearchState.Idle, controller.state)
        assertEquals(null, controller.type)
    }

    @Test
    fun `a shortcut clears what was typed, and typing after it narrows within the type`() = runBlocking {
        controller.onQuery("aula 405")
        results()
        controller.toggle("RESTROOM")
        assertEquals("", controller.query)
        results()
        assertEquals(null to "RESTROOM", api.asked.last().first to api.asked.last().second)
        controller.onQuery("norte")
        results()
        assertEquals("norte" to "RESTROOM", api.asked.last().first to api.asked.last().second)
    }

    @Test
    fun `clearing the field and the shortcut goes back to the buildings`() = runBlocking {
        controller.toggle("RESTROOM")
        controller.onQuery("norte")
        results()
        controller.clear()
        assertEquals(SearchState.Idle, controller.state)
        assertEquals("", controller.query)
    }

    @Test
    fun `no results is its own answer, which suggests nothing the API did not find`() = runBlocking {
        api.none = true
        controller.onQuery("sistem")
        assertEquals(SearchState.Empty, settled())
    }

    @Test
    fun `no network and a failure are different, and asking again works`() = runBlocking {
        api.error = IOException("offline")
        controller.onQuery("aula")
        assertEquals(SearchState.Offline, settled())

        api.error = IllegalStateException("boom")
        controller.retry()
        assertEquals(SearchState.Failed, settled())

        api.error = null
        controller.retry()
        assertTrue(settled() is SearchState.Results)
    }

    @Test
    fun `the next page is added to the list, once`() = runBlocking {
        api.total = 45
        controller.onQuery("aula")
        val first = results()
        assertEquals(20, first.items.size)
        assertTrue(first.hasMore)

        api.slow["aula"] = 300 // keeps the first loadMore in flight when the second comes
        controller.loadMore()
        controller.loadMore() // while the first is in flight: ignored
        withTimeout(5_000) { while ((controller.state as SearchState.Results).items.size < 40) delay(5) }

        val second = controller.state as SearchState.Results
        assertEquals(40, second.items.size)
        assertEquals(listOf("aula" to 0, "aula" to 1), api.asked.map { it.first to it.third })
        assertEquals(45, second.total)
    }

    @Test
    fun `a result that comes in two pages is listed once, and the next page is still the next`() = runBlocking {
        api.total = 65
        api.repeatFirstOfNextPage = true
        controller.onQuery("aula")
        results()
        controller.loadMore()
        withTimeout(5_000) { while ((controller.state as SearchState.Results).items.size < 39) delay(5) }
        val second = controller.state as SearchState.Results
        assertEquals(39, second.items.size)
        assertEquals(second.items.size, second.items.distinctBy { it.buildingCode to it.code }.size)

        controller.loadMore()
        withTimeout(5_000) { while ((controller.state as SearchState.Results).items.size < 58) delay(5) }
        assertEquals(listOf(0, 1, 2), api.asked.map { it.third })
    }

    @Test
    fun `a page that does not arrive keeps what was read and says so`() = runBlocking {
        api.total = 45
        controller.onQuery("aula")
        results()
        api.error = IOException("offline")

        controller.loadMore()
        withTimeout(5_000) { while ((controller.state as SearchState.Results).loadingMore) delay(5) }

        val state = controller.state as SearchState.Results
        assertEquals(20, state.items.size)
        assertTrue(state.moreFailed)
        assertTrue(state.hasMore)
    }

    @Test
    fun `there is no next page after the last one`() = runBlocking {
        api.total = 5
        controller.onQuery("aula")
        val only = results()
        assertFalse(only.hasMore)
        controller.loadMore()
        delay(100)
        assertEquals(1, api.asked.size)
    }

    @Test
    fun `the shortcuts are read once and none is the catalogue's failure`() = runBlocking {
        controller.loadShortcuts { types -> types.map { SearchShortcut(it.code, it.name, "wc") } }
        withTimeout(5_000) { while (controller.shortcuts.isEmpty()) delay(5) }
        assertEquals(listOf("RESTROOM"), controller.shortcuts.map { it.typeCode })
        controller.loadShortcuts { emptyList() }
        delay(50)
        assertEquals(1, controller.shortcuts.size)
    }

    private class FakeSearch : SearchApi {
        var error: Exception? = null
        var none = false
        var total = 45
        var repeatFirstOfNextPage = false
        val slow = mutableMapOf<String, Long>()
        val asked = java.util.concurrent.CopyOnWriteArrayList<Triple<String?, String?, Int>>()

        override suspend fun search(q: String?, type: String?, page: Int, size: Int): SpacePage {
            slow[q]?.let { delay(it) }
            asked += Triple(q, type, page)
            error?.let { throw it }
            if (none) return SpacePage()
            val from = (page * size).coerceAtMost(total)
            val to = (from + size).coerceAtMost(total)
            val content = (from until to).map { hitOf(it, q, type) }
            // Page n starts with the last result of page n - 1, as a tie broken by a repeated code can do.
            val shown = if (repeatFirstOfNextPage && page > 0) listOf(hitOf(from - 1, q, type)) + content.drop(1) else content
            return SpacePage(shown, page, total, last = to >= total)
        }

        private fun hitOf(i: Int, q: String?, type: String?) =
            SpaceHit("S$i", "$i", if (q == "rapida") "rapida" else "Espacio $i", type ?: "CLASSROOM", "Aula", "EC", "P4")

        override suspend fun spaceTypes() = listOf(SpaceType("RESTROOM", "Baño", "FACILITIES"))
    }

    private class FakeMap : MapApi {
        override suspend fun buildings() =
            listOf(Building("EC", "Edificio Central", "Sede Principal", floors = listOf(BuildingFloor("P4", "Piso 4", 4.0))))

        override suspend fun floor(building: String, floor: String, etag: String?): Response<FloorPlan> = error("not used")
        override suspend fun space(room: String, buildingCode: String): SpaceDetail = error("not used")
    }
}
