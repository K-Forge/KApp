package co.edu.konradlorenz.kapp.ui.lostfound

import co.edu.konradlorenz.kapp.data.lostfound.Category
import co.edu.konradlorenz.kapp.data.lostfound.ItemFilter
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.Page
import co.edu.konradlorenz.kapp.data.lostfound.Place
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
import co.edu.konradlorenz.kapp.data.map.Building
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the person feels of Buscar: a failed read is never an empty list, and a cursor never crosses filters. */
class ItemSearchControllerTest {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    @After
    fun stop() = scope.cancel()

    private fun item(id: String, category: String = "KEYS", building: String = "EC") =
        PublicItem(id, category, category, Place(building, building), "2026-12-22")

    private val asked = mutableListOf<Pair<ItemFilter, String?>>()
    private var answer: suspend (ItemFilter, String?) -> LostFoundResult<Page<PublicItem>> = { _, _ ->
        LostFoundResult.Ok(Page(listOf(item("a"), item("b")), "cursor-1"))
    }

    private fun controller(
        categories: LostFoundResult<List<Category>> = LostFoundResult.Ok(listOf(Category("KEYS", "Llaves", true))),
        buildings: LostFoundResult<List<Building>> = LostFoundResult.Ok(listOf(Building("EC", "Edificio Central", "Principal"))),
    ) = ItemSearchController(
        scope,
        { filter, cursor -> asked += filter to cursor; answer(filter, cursor) },
        { categories },
        { buildings },
    )

    private suspend fun ItemSearchController.settled(): ItemListState {
        withTimeout(5_000) { while (list == ItemListState.Loading || (list as? ItemListState.Loaded)?.loadingMore == true) delay(5) }
        return list
    }

    @Test
    fun `opening reads the first page without a cursor, and the choices of both filters`() = runBlocking {
        val c = controller().also { it.start() }
        val loaded = c.settled() as ItemListState.Loaded
        assertEquals(listOf("a", "b"), loaded.items.map { it.id })
        assertEquals("cursor-1", loaded.nextCursor)
        assertEquals(listOf(ItemFilter() to null), asked)
        withTimeout(5_000) { while (c.categories == Options.Loading || c.buildings == Options.Loading) delay(5) }
        assertEquals("Llaves", (c.categories as Options.Ready).values.single().name)
        assertEquals("EC", (c.buildings as Options.Ready).values.single().code)
    }

    @Test
    fun `a page with no objects is the only empty`() = runBlocking {
        answer = { _, _ -> LostFoundResult.Ok(Page(emptyList(), null)) }
        val c = controller().also { it.start() }
        assertEquals(ItemListState.Loaded(emptyList(), null), c.settled())
    }

    @Test
    fun `a service that is off or busy is a failure, never an empty list`() = runBlocking {
        for (problem in listOf(LostFoundProblem.Unavailable, LostFoundProblem.Busy(3), LostFoundProblem.Offline, LostFoundProblem.Failed)) {
            answer = { _, _ -> LostFoundResult.Failed(problem) }
            val c = controller().also { it.start() }
            assertEquals(ItemListState.Failed(problem), c.settled())
        }
    }

    @Test
    fun `retrying after a failure reads the first page again`() = runBlocking {
        answer = { _, _ -> LostFoundResult.Failed(LostFoundProblem.Unavailable) }
        val c = controller().also { it.start() }
        c.settled()
        answer = { _, _ -> LostFoundResult.Ok(Page(listOf(item("a")), null)) }
        c.retry()
        assertEquals(listOf("a"), (c.settled() as ItemListState.Loaded).items.map { it.id })
    }

    @Test
    fun `a filter starts again and the cursor of the old one is never sent with it`() = runBlocking {
        val c = controller().also { it.start() }
        c.settled()
        c.setCategory("KEYS")
        c.settled()
        c.setBuilding("EC")
        c.settled()
        assertEquals(
            listOf(
                ItemFilter() to null,
                ItemFilter("KEYS") to null,
                ItemFilter("KEYS", "EC") to null,
            ),
            asked,
        )
    }

    @Test
    fun `choosing the same filter again asks nothing`() = runBlocking {
        val c = controller().also { it.start() }
        c.settled()
        c.setCategory(null)
        assertEquals(1, asked.size)
    }

    @Test
    fun `more goes back with the cursor as it came, with the filter it belongs to`() = runBlocking {
        val c = controller().also { it.start() }
        c.settled()
        c.setCategory("KEYS")
        c.settled()
        answer = { _, cursor -> LostFoundResult.Ok(Page(listOf(item("c")), if (cursor == "cursor-1") null else "x")) }
        c.loadMore()
        val loaded = c.settled() as ItemListState.Loaded
        assertEquals(listOf("a", "b", "c"), loaded.items.map { it.id })
        assertNull(loaded.nextCursor)
        assertEquals(ItemFilter("KEYS") to "cursor-1", asked.last())
    }

    @Test
    fun `a repeated object is not listed twice`() = runBlocking {
        val c = controller().also { it.start() }
        c.settled()
        answer = { _, _ -> LostFoundResult.Ok(Page(listOf(item("b"), item("c")), null)) }
        c.loadMore()
        assertEquals(listOf("a", "b", "c"), (c.settled() as ItemListState.Loaded).items.map { it.id })
    }

    @Test
    fun `a page that fails keeps what was read and says why`() = runBlocking {
        val c = controller().also { it.start() }
        c.settled()
        answer = { _, _ -> LostFoundResult.Failed(LostFoundProblem.Offline) }
        c.loadMore()
        val loaded = c.settled() as ItemListState.Loaded
        assertEquals(2, loaded.items.size)
        assertEquals(LostFoundProblem.Offline, loaded.moreProblem)
        assertEquals("cursor-1", loaded.nextCursor)
    }

    @Test
    fun `an older answer never replaces a newer one`() = runBlocking {
        val slow = CompletableDeferred<Unit>()
        answer = { filter, _ ->
            if (filter.categoryCode == null) slow.await()
            LostFoundResult.Ok(Page(listOf(item(filter.categoryCode ?: "old")), null))
        }
        val c = controller().also { it.start() }
        c.setCategory("KEYS")
        assertEquals(listOf("KEYS"), (c.settled() as ItemListState.Loaded).items.map { it.id })
        slow.complete(Unit)
        delay(100)
        assertEquals(listOf("KEYS"), (c.list as ItemListState.Loaded).items.map { it.id })
    }

    @Test
    fun `a filter whose choices could not be read says so, and can be read again`() = runBlocking {
        val c = controller(categories = LostFoundResult.Failed(LostFoundProblem.Unavailable)).also { it.start() }
        withTimeout(5_000) { while (c.categories == Options.Loading) delay(5) }
        assertTrue(c.categories is Options.Failed)
    }
}
