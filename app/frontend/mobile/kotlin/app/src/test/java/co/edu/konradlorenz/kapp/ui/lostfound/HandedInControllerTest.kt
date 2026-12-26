package co.edu.konradlorenz.kapp.ui.lostfound

import co.edu.konradlorenz.kapp.data.lostfound.HandedInItem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.Page
import co.edu.konradlorenz.kapp.data.lostfound.Place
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
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Entregados: empty is only a 200 with nothing; a failed read is never an empty list. */
class HandedInControllerTest {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    @After
    fun stop() = scope.cancel()

    private fun item(id: String, status: String = "IN_STORAGE") = HandedInItem(
        id, status, "KEYS", "Llaves", Place("EC", "Edificio Central"), "2026-12-22", "2026-12-22T14:40:00-05:00",
    )

    private var pages: suspend (String?) -> LostFoundResult<Page<HandedInItem>> =
        { LostFoundResult.Ok(Page(listOf(item("a"), item("b", "DELIVERED")), null)) }

    private fun controller() = HandedInController(scope) { pages(it) }

    private fun wait(done: () -> Boolean) = runBlocking { withTimeout(3000) { while (!done()) delay(5) } }

    @Test
    fun `a 200 with objects is shown and a 200 with none is the only empty`() {
        val c = controller()
        c.start()
        wait { c.list is HandedInListState.Loaded }
        assertEquals(listOf("a", "b"), (c.list as HandedInListState.Loaded).items.map { it.id })
        pages = { LostFoundResult.Ok(Page(emptyList(), null)) }
        c.start()
        wait { (c.list as? HandedInListState.Loaded)?.items?.isEmpty() == true }
        assertFalse((c.list as HandedInListState.Loaded).unreadable)
    }

    @Test
    fun `a failed first read is a failure and never an empty list`() {
        pages = { LostFoundResult.Failed(LostFoundProblem.Unavailable) }
        val c = controller()
        c.start()
        wait { c.list is HandedInListState.Failed }
        assertEquals(HandedInListState.Failed(LostFoundProblem.Unavailable), c.list)
    }

    @Test
    fun `a failed read again keeps what was shown and says it may be old`() {
        val c = controller()
        c.start()
        wait { c.list is HandedInListState.Loaded }
        pages = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        c.start()
        wait { (c.list as? HandedInListState.Loaded)?.staleProblem != null }
        val list = c.list as HandedInListState.Loaded
        assertEquals(2, list.items.size)
        assertFalse(list.unreadable)
    }

    @Test
    fun `an empty list that could not be read again is unreadable, not empty`() {
        pages = { LostFoundResult.Ok(Page(emptyList(), null)) }
        val c = controller()
        c.start()
        wait { c.list is HandedInListState.Loaded }
        pages = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        c.start()
        wait { (c.list as? HandedInListState.Loaded)?.staleProblem != null }
        assertTrue((c.list as HandedInListState.Loaded).unreadable)
    }

    @Test
    fun `the next page is added without repeating an object and keeps the cursor exactly`() {
        var asked: String? = "none"
        pages = {
            asked = it
            if (it == null) LostFoundResult.Ok(Page(listOf(item("a")), "c=1&x"))
            else LostFoundResult.Ok(Page(listOf(item("a"), item("b")), null))
        }
        val c = controller()
        c.start()
        wait { c.list is HandedInListState.Loaded }
        c.loadMore()
        wait { (c.list as HandedInListState.Loaded).nextCursor == null }
        assertEquals("c=1&x", asked)
        assertEquals(listOf("a", "b"), (c.list as HandedInListState.Loaded).items.map { it.id })
    }

    @Test
    fun `a page that fails keeps the list and offers to try again`() {
        pages = {
            if (it == null) LostFoundResult.Ok(Page(listOf(item("a")), "n"))
            else LostFoundResult.Failed(LostFoundProblem.Offline)
        }
        val c = controller()
        c.start()
        wait { c.list is HandedInListState.Loaded }
        c.loadMore()
        wait { (c.list as HandedInListState.Loaded).moreProblem != null }
        val list = c.list as HandedInListState.Loaded
        assertEquals(1, list.items.size)
        assertFalse(list.loadingMore)
    }

    @Test
    fun `reading the first page again does not leave a Ver mas loading for ever`() {
        val never = CompletableDeferred<Unit>()
        var first = true
        pages = {
            if (it != null) { never.await(); LostFoundResult.Ok(Page(emptyList(), null)) }
            else if (first) { first = false; LostFoundResult.Ok(Page(listOf(item("a")), "n")) }
            else LostFoundResult.Failed(LostFoundProblem.Offline)
        }
        val c = controller()
        c.start()
        wait { c.list is HandedInListState.Loaded }
        c.loadMore()
        wait { (c.list as HandedInListState.Loaded).loadingMore }
        c.start()
        wait { (c.list as? HandedInListState.Loaded)?.staleProblem != null }
        assertFalse((c.list as HandedInListState.Loaded).loadingMore)
    }
}
