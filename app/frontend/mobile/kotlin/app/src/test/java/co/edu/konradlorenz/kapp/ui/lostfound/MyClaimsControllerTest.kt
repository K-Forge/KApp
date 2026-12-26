package co.edu.konradlorenz.kapp.ui.lostfound

import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.MyClaim
import co.edu.konradlorenz.kapp.data.lostfound.Page
import co.edu.konradlorenz.kapp.data.lostfound.Place
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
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
import org.junit.Assert.assertTrue
import org.junit.Test

/** Mis reclamos: a failed read is not an empty list, and a retire is followed by what the server says. */
class MyClaimsControllerTest {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    @After
    fun stop() = scope.cancel()

    private fun claim(id: String, status: String = "PENDING") = MyClaim(
        id, status, PublicItem("i$id", "KEYS", "Llaves", Place("EC", "Edificio Central"), "2026-12-22"),
        "2026-12-23T10:00:00-05:00", "2026-12-23T10:00:00-05:00",
    )

    private var pages: suspend (String?) -> LostFoundResult<Page<MyClaim>> =
        { LostFoundResult.Ok(Page(listOf(claim("a"), claim("b", "CONFIRMED")), null)) }
    private var cancelling: suspend (String) -> LostFoundResult<MyClaim> =
        { LostFoundResult.Ok(claim(it, "CANCELLED")) }
    private var cancels = 0

    private fun controller() = MyClaimsController(scope, { pages(it) }, { cancels++; cancelling(it) })

    private fun wait(done: () -> Boolean) = runBlocking { withTimeout(3000) { while (!done()) delay(5) } }

    @Test
    fun `a failed read is a failure, never an empty list`() {
        pages = { LostFoundResult.Failed(LostFoundProblem.Unavailable) }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Failed }
        assertEquals(ClaimListState.Failed(LostFoundProblem.Unavailable), c.list)
    }

    @Test
    fun `an empty page is the only empty`() {
        pages = { LostFoundResult.Ok(Page(emptyList(), null)) }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        assertTrue((c.list as ClaimListState.Loaded).claims.isEmpty())
    }

    @Test
    fun `a retired claim shows as cancelled in place`() {
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.retire("a")
        wait { (c.list as ClaimListState.Loaded).claims.first().status == "CANCELLED" }
        assertTrue(c.retiring.isEmpty())
    }

    @Test
    fun `a second tap while one retire runs does nothing`() {
        val gate = CompletableDeferred<Unit>()
        cancelling = { gate.await(); LostFoundResult.Ok(claim(it, "CANCELLED")) }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.retire("a")
        wait { "a" in c.retiring }
        c.retire("a")
        gate.complete(Unit)
        wait { c.retiring.isEmpty() }
        assertEquals(1, cancels)
    }

    @Test
    fun `a refused retire reads the list again and says why`() {
        var reads = 0
        pages = {
            reads++
            LostFoundResult.Ok(Page(listOf(claim("a", if (reads > 1) "REJECTED" else "PENDING")), null))
        }
        cancelling = { LostFoundResult.Failed(LostFoundProblem.Conflict) }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.retire("a")
        // The list and the note are set one after the other: wait for both, not for the first.
        wait { (c.list as? ClaimListState.Loaded)?.claims?.first()?.status == "REJECTED" && c.cancelNote != null }
        assertEquals(CancelNote(LostFoundProblem.Conflict), c.cancelNote)
    }

    @Test
    fun `a failed re-read keeps the list that was shown`() {
        var reads = 0
        pages = {
            if (++reads == 1) LostFoundResult.Ok(Page(listOf(claim("a")), null))
            else LostFoundResult.Failed(LostFoundProblem.Offline)
        }
        cancelling = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.retire("a")
        wait { c.cancelNote != null && c.retiring.isEmpty() }
        assertTrue(c.list is ClaimListState.Loaded)
        assertEquals(LostFoundProblem.Offline, c.cancelNote?.problem)
    }

    @Test
    fun `a page that arrives after a retire does not bring the claim back`() {
        val gate = CompletableDeferred<Unit>()
        pages = {
            if (it == null) LostFoundResult.Ok(Page(listOf(claim("a")), "n"))
            else { gate.await(); LostFoundResult.Ok(Page(listOf(claim("c")), null)) }
        }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.loadMore()
        wait { (c.list as ClaimListState.Loaded).loadingMore }
        c.retire("a")
        wait { (c.list as ClaimListState.Loaded).claims.first().status == "CANCELLED" }
        gate.complete(Unit)
        wait { (c.list as ClaimListState.Loaded).claims.size == 2 }
        assertEquals(listOf("CANCELLED", "PENDING"), (c.list as ClaimListState.Loaded).claims.map { it.status })
    }

    @Test
    fun `a failed re-read does not leave Ver mas loading for ever and says the list may be old`() {
        val never = CompletableDeferred<Unit>()
        var first = true
        pages = {
            if (it != null) { never.await(); LostFoundResult.Ok(Page(emptyList(), null)) }
            else if (first) { first = false; LostFoundResult.Ok(Page(listOf(claim("a")), "n")) }
            else LostFoundResult.Failed(LostFoundProblem.Offline)
        }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.loadMore()
        wait { (c.list as ClaimListState.Loaded).loadingMore }
        c.retry()
        wait { (c.list as ClaimListState.Loaded).staleProblem != null }
        val shown = c.list as ClaimListState.Loaded
        assertEquals(false, shown.loadingMore)
        assertEquals(LostFoundProblem.Offline, shown.staleProblem)
        assertEquals("n", shown.nextCursor)
    }

    @Test
    fun `a refused retire whose re-read fails marks the list as maybe old`() {
        var reads = 0
        pages = {
            if (++reads == 1) LostFoundResult.Ok(Page(listOf(claim("a")), null))
            else LostFoundResult.Failed(LostFoundProblem.Unavailable)
        }
        cancelling = { LostFoundResult.Failed(LostFoundProblem.Conflict) }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.retire("a")
        wait { c.retiring.isEmpty() && c.cancelNote != null }
        assertEquals(LostFoundProblem.Unavailable, (c.list as ClaimListState.Loaded).staleProblem)
    }

    @Test
    fun `a lost answer whose re-read shows the claim cancelled leaves no note`() {
        var reads = 0
        pages = {
            reads++
            LostFoundResult.Ok(Page(listOf(claim("a", if (reads > 1) "CANCELLED" else "PENDING")), null))
        }
        cancelling = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.retire("a")
        wait { c.retiring.isEmpty() && reads > 1 }
        assertEquals(null, c.cancelNote)
        assertEquals("CANCELLED", (c.list as ClaimListState.Loaded).claims.first().status)
    }

    @Test
    fun `an empty list after a failed read is unreadable, never no claims`() {
        var reads = 0
        pages = {
            if (++reads == 1) LostFoundResult.Ok(Page(emptyList(), null))
            else LostFoundResult.Failed(LostFoundProblem.Offline)
        }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        assertEquals(false, (c.list as ClaimListState.Loaded).unreadable)
        c.start()
        wait { (c.list as ClaimListState.Loaded).staleProblem != null }
        assertTrue((c.list as ClaimListState.Loaded).unreadable)
    }

    @Test
    fun `reading again on entering keeps what was shown and shows what changed`() {
        var reads = 0
        pages = {
            reads++
            LostFoundResult.Ok(Page(listOf(claim("a", if (reads > 1) "CONFIRMED" else "PENDING")), null))
        }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.start()
        assertTrue(c.list is ClaimListState.Loaded)
        wait { (c.list as ClaimListState.Loaded).claims.first().status == "CONFIRMED" }
    }

    @Test
    fun `a read that left before a retire cannot draw the claim pending again`() {
        val late = CompletableDeferred<Unit>()
        var reads = 0
        pages = {
            reads++
            when (reads) {
                1 -> LostFoundResult.Ok(Page(listOf(claim("a")), null))
                // The second read left before the retire and is answered after it, with the old state.
                2 -> { late.await(); LostFoundResult.Ok(Page(listOf(claim("a", "PENDING")), null)) }
                // The read after the retire says what the server says now.
                else -> LostFoundResult.Ok(Page(listOf(claim("a", "CANCELLED")), null))
            }
        }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.start()
        wait { reads == 2 }
        c.retire("a")
        wait { (c.list as? ClaimListState.Loaded)?.claims?.first()?.status == "CANCELLED" }
        late.complete(Unit)
        runBlocking { delay(150) }
        assertEquals("CANCELLED", (c.list as ClaimListState.Loaded).claims.first().status)
    }

    @Test
    fun `a retire that drops a read in flight reads again and the other claims are current`() {
        val late = CompletableDeferred<Unit>()
        var reads = 0
        pages = {
            reads++
            when (reads) {
                1 -> LostFoundResult.Ok(Page(listOf(claim("a"), claim("b", "CONFIRMED")), null))
                // The read that left before the retire, never answered in time.
                2 -> { late.await(); LostFoundResult.Ok(Page(listOf(claim("a"), claim("b", "CONFIRMED")), null)) }
                // The one after the retire: Reception has completed the other claim meanwhile.
                else -> LostFoundResult.Ok(Page(listOf(claim("a", "CANCELLED"), claim("b", "COMPLETED")), null))
            }
        }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.start()
        wait { reads == 2 }
        c.retire("a")
        wait { (c.list as? ClaimListState.Loaded)?.claims?.map { it.status } == listOf("CANCELLED", "COMPLETED") }
        late.complete(Unit)
        runBlocking { delay(150) }
        assertEquals(listOf("CANCELLED", "COMPLETED"), (c.list as ClaimListState.Loaded).claims.map { it.status })
    }

    @Test
    fun `a Ver mas in flight when the list is read again and a retire answers does not stay loading for ever`() {
        val gate = CompletableDeferred<Unit>()
        val never = CompletableDeferred<Unit>()
        var firstPage = 0
        pages = {
            if (it != null) {
                never.await()
                LostFoundResult.Ok(Page(listOf(claim("z")), null))
            } else {
                firstPage++
                if (firstPage == 2) gate.await()
                LostFoundResult.Ok(Page(listOf(claim("a"), claim("b")), "n"))
            }
        }
        val c = controller()
        c.start()
        wait { c.list is ClaimListState.Loaded }
        c.loadMore()
        wait { (c.list as ClaimListState.Loaded).loadingMore }
        // Reading again cancels the Ver mas and waits on the gate; the retire answers meanwhile.
        c.start()
        wait { firstPage == 2 }
        c.retire("a")
        wait { firstPage == 3 && (c.list as? ClaimListState.Loaded)?.loadingMore == false }
        // Ver mas works again.
        c.loadMore()
        wait { (c.list as ClaimListState.Loaded).loadingMore }
        assertTrue((c.list as ClaimListState.Loaded).nextCursor != null)
    }
}
