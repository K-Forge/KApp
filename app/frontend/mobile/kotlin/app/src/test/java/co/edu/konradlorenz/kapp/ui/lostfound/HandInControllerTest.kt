package co.edu.konradlorenz.kapp.ui.lostfound

import co.edu.konradlorenz.kapp.data.lostfound.HandInField
import co.edu.konradlorenz.kapp.data.lostfound.HandInForm
import co.edu.konradlorenz.kapp.data.lostfound.HandInIssue
import co.edu.konradlorenz.kapp.data.lostfound.HandInRequest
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
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.util.concurrent.TimeUnit

/** Handing in: checks before sending, one message for a 403, the wait of a 429, and a lost answer is read again. */
class HandInControllerTest {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    @After
    fun stop() = scope.cancel()

    private val now = Instant.parse("2026-12-23T17:00:00Z")
    private var clock = 0L
    private var sends = 0
    private var send: suspend () -> LostFoundResult<HandedInItem> = { LostFoundResult.Ok(item("new")) }
    private var reads = mutableListOf<LostFoundResult<Page<HandedInItem>>>(ok())

    private fun item(id: String) = HandedInItem(
        id, "IN_STORAGE", "KEYS", "Llaves", Place("EC", "Edificio Central"), "2026-12-22", "2026-12-22T14:40:00-05:00",
    )

    private fun ok(vararg ids: String) = LostFoundResult.Ok(Page(ids.map { item(it) }, null))

    private fun controller() = HandInController(
        scope,
        handIn = { _: HandInRequest -> sends++; send() },
        firstPage = { if (reads.size > 1) reads.removeAt(0) else reads.first() },
        nanos = { clock },
    )

    private fun form(code: String = "K7QM2XRP", description: String = "Llavero azul con tres llaves") = HandInForm(
        code, "KEYS", description, "EC", null, null, now.minusSeconds(3600),
    )

    private fun HandInController.await(done: (HandInState) -> Boolean) = runBlocking {
        withTimeout(3000) { while (!done(state)) delay(5) }
    }

    @Test
    fun `a form that the contract would refuse is not sent and names its fields`() {
        val c = controller()
        c.send(form(code = "ABC", description = "no"), now)
        val editing = c.state as HandInState.Editing
        assertEquals(HandInIssue.DescriptionShort, editing.issues[HandInField.Description])
        assertEquals(HandInIssue.CodeShape, editing.issues[HandInField.Code])
        assertEquals(0, sends)
    }

    @Test
    fun `a good form is sent`() {
        val c = controller()
        c.send(form(), now)
        c.await { it == HandInState.Sent }
        assertEquals(1, sends)
    }

    @Test
    fun `a double tap sends once`() {
        val gate = CompletableDeferred<Unit>()
        send = { gate.await(); LostFoundResult.Ok(item("new")) }
        val c = controller()
        c.send(form(), now)
        c.send(form(), now)
        c.await { it == HandInState.Sending }
        gate.complete(Unit)
        c.await { it == HandInState.Sent }
        assertEquals(1, sends)
    }

    @Test
    fun `when the hand-ins cannot be read before sending nothing is sent and the form stays open`() {
        reads = mutableListOf(LostFoundResult.Failed(LostFoundProblem.Offline))
        val c = controller()
        c.send(form(), now)
        c.await { it == HandInState.Editing(problem = LostFoundProblem.Offline) }
        assertEquals(0, sends)
    }

    @Test
    fun `a 403 is one message on the code whatever its cause and the form stays`() {
        send = { LostFoundResult.Failed(LostFoundProblem.CodeRejected) }
        val c = controller()
        c.send(form(), now)
        c.await { it is HandInState.Editing }
        assertEquals(mapOf(HandInField.Code to HandInIssue.CodeRejected), (c.state as HandInState.Editing).issues)
    }

    @Test
    fun `a 400 with a field goes under that field and one without goes to the whole form`() {
        send = { LostFoundResult.Failed(LostFoundProblem.Invalid("place.floorCode", "Ese piso no existe")) }
        val c = controller()
        c.send(form(), now)
        c.await { it is HandInState.Editing }
        assertEquals(mapOf(HandInField.Place to HandInIssue.Server("Ese piso no existe")), (c.state as HandInState.Editing).issues)
        c.edit()
        send = { LostFoundResult.Failed(LostFoundProblem.Invalid(null, null)) }
        c.send(form(), now)
        c.await { it is HandInState.Editing && it.problem != null }
        assertEquals(HandInState.Editing(problem = LostFoundProblem.Invalid(null, null)), c.state)
    }

    @Test
    fun `a 429 waits, announces the wait once, counts down and opens the form again at zero`() {
        send = { LostFoundResult.Failed(LostFoundProblem.Throttled(90)) }
        val c = controller()
        c.send(form(), now)
        c.await { it == HandInState.Waiting }
        assertEquals(90, c.waitSeconds)
        assertEquals(90, c.announcedWait)
        // Nothing is sent while it waits, not even by a tap.
        c.send(form(), now)
        assertEquals(1, sends)
        clock += TimeUnit.SECONDS.toNanos(30)
        c.tick()
        assertEquals(60, c.waitSeconds)
        assertEquals(90, c.announcedWait)
        clock += TimeUnit.SECONDS.toNanos(60)
        c.tick()
        assertEquals(HandInState.Editing(), c.state)
    }

    @Test
    fun `a 429 with no readable wait is a refusal of the whole form`() {
        send = { LostFoundResult.Failed(LostFoundProblem.Throttled(null)) }
        val c = controller()
        c.send(form(), now)
        c.await { it is HandInState.Editing }
        assertEquals(HandInState.Editing(problem = LostFoundProblem.Throttled(null)), c.state)
    }

    @Test
    fun `a 503 with a wait is try again and the form is kept`() {
        send = { LostFoundResult.Failed(LostFoundProblem.Busy(5)) }
        val c = controller()
        c.send(form(), now)
        c.await { it is HandInState.Editing }
        assertEquals(HandInState.Editing(problem = LostFoundProblem.Busy(5)), c.state)
        send = { LostFoundResult.Ok(item("new")) }
        c.send(form(), now)
        c.await { it == HandInState.Sent }
    }

    @Test
    fun `a lost answer with the object in the list is sent`() {
        reads = mutableListOf(ok("old"), ok("old", "new"))
        send = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        val c = controller()
        c.send(form(), now)
        c.await { it == HandInState.Sent }
    }

    @Test
    fun `a lost answer with the list read and no new object lets the person send again`() {
        reads = mutableListOf(ok("old"), ok("old"))
        send = { LostFoundResult.Failed(LostFoundProblem.Unavailable) }
        val c = controller()
        c.send(form(), now)
        c.await { it == HandInState.NotSent }
        send = { LostFoundResult.Ok(item("new")) }
        c.send(form(), now)
        c.await { it == HandInState.Sent }
    }

    @Test
    fun `a lost answer with the list unreadable affirms nothing, offers no second send and recheck can settle it`() {
        reads = mutableListOf(ok("old"), LostFoundResult.Failed(LostFoundProblem.Offline))
        send = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        val c = controller()
        c.send(form(), now)
        c.await { it == HandInState.Unsure }
        // A new send would be refused for a code the first one may have spent.
        c.send(form(code = "AAAAAAAA"), now)
        assertEquals(1, sends)
        assertEquals(HandInState.Unsure, c.state)
        reads = mutableListOf(ok("old", "new"))
        c.recheck()
        c.await { it == HandInState.Sent }
        assertEquals(1, sends)
    }

    @Test
    fun `a 403 after a lost answer is read before it is said, and an arrived object is not refused`() {
        reads = mutableListOf(ok("old"), ok("old"), ok("old"), ok("old", "new"))
        var calls = 0
        send = {
            calls++
            LostFoundResult.Failed(if (calls == 1) LostFoundProblem.Offline else LostFoundProblem.CodeRejected)
        }
        val c = controller()
        c.send(form(), now)
        c.await { it == HandInState.NotSent }
        c.send(form(), now)
        c.await { it == HandInState.Sent }
        assertTrue(sends == 2)
    }

    @Test
    fun `a first attempt that arrived late is found before a second send and nothing is sent again`() {
        reads = mutableListOf(ok("old"), ok("old"), ok("old", "new"))
        send = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        val c = controller()
        c.send(form(), now)
        c.await { it == HandInState.NotSent }
        c.send(form(), now)
        c.await { it == HandInState.Sent }
        assertEquals(1, sends)
    }
}
