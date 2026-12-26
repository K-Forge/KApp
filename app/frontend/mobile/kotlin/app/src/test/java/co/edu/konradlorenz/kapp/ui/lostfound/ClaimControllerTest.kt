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

/** The claim form: limits before sending, one send per tap, and a lost answer is neither a failure nor a success. */
class ClaimControllerTest {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    @After
    fun stop() = scope.cancel()

    private fun claim(id: String, status: String = "PENDING", item: String = "item1") = MyClaim(
        id, status, PublicItem(item, "KEYS", "Llaves", Place("EC", "Edificio Central"), "2026-12-22"),
        "2026-12-23T10:00:00-05:00", "2026-12-23T10:00:00-05:00",
    )

    private val text = "Un llavero azul con tres llaves y un muñeco verde"
    private var sends = 0
    private var send: suspend () -> LostFoundResult<MyClaim> = { LostFoundResult.Ok(claim("c2")) }
    private var reads = mutableListOf<LostFoundResult<Page<MyClaim>>>()

    private fun controller() = ClaimController(
        scope, "item1",
        claim = { _, _ -> sends++; send() },
        firstPage = { if (reads.size > 1) reads.removeAt(0) else reads.first() },
    )

    private fun ok(vararg c: MyClaim) = LostFoundResult.Ok(Page(c.toList(), null))

    private fun ClaimController.await(done: (ClaimFormState) -> Boolean) = runBlocking {
        withTimeout(3000) { while (!done(state)) delay(5) }
    }

    @Test
    fun `a description outside the contract's limits is not sent`() {
        reads = mutableListOf(ok())
        val c = controller()
        c.send("corto")
        assertEquals(ClaimFormState.Editing(tooShort = true), c.state)
        c.send("x".repeat(501))
        assertEquals(ClaimFormState.Editing(tooLong = true), c.state)
        assertEquals(0, sends)
    }

    @Test
    fun `an answer is sent`() {
        reads = mutableListOf(ok())
        val c = controller()
        c.send(text)
        c.await { it == ClaimFormState.Sent }
        assertEquals(1, sends)
    }

    @Test
    fun `a double tap sends once`() {
        reads = mutableListOf(ok())
        val gate = CompletableDeferred<Unit>()
        send = { gate.await(); LostFoundResult.Ok(claim("c2")) }
        val c = controller()
        c.send(text)
        c.await { it == ClaimFormState.Sending }
        c.send(text)
        c.send(text)
        gate.complete(Unit)
        c.await { it == ClaimFormState.Sent }
        assertEquals(1, sends)
    }

    @Test
    fun `a refusal is said as it is and the form stays open`() {
        reads = mutableListOf(ok())
        send = { LostFoundResult.Failed(LostFoundProblem.Conflict) }
        val c = controller()
        c.send(text)
        c.await { it is ClaimFormState.Editing }
        assertEquals(ClaimFormState.Editing(problem = LostFoundProblem.Conflict), c.state)
    }

    @Test
    fun `a lost answer with the claim in the list is sent, even if Reception already rejected it`() {
        reads = mutableListOf(ok(claim("c1", item = "other")), ok(claim("c2", "REJECTED"), claim("c1", item = "other")))
        send = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        val c = controller()
        c.send(text)
        c.await { it == ClaimFormState.Sent }
    }

    @Test
    fun `a lost answer with the list read and no new claim lets the person try again`() {
        reads = mutableListOf(ok(claim("c1", item = "other")))
        send = { LostFoundResult.Failed(LostFoundProblem.Unavailable) }
        val c = controller()
        c.send(text)
        c.await { it == ClaimFormState.NotSent }
        c.edit()
        assertTrue(c.state is ClaimFormState.Editing)
    }

    @Test
    fun `a lost answer with the list unreadable affirms nothing and offers nothing`() {
        reads = mutableListOf(ok(), LostFoundResult.Failed(LostFoundProblem.Offline))
        send = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        val c = controller()
        c.send(text)
        c.await { it == ClaimFormState.Unsure }
    }

    @Test
    fun `when the list before sending cannot be read nothing is sent and the form stays open`() {
        reads = mutableListOf(LostFoundResult.Failed(LostFoundProblem.Offline))
        val c = controller()
        c.send(text)
        c.await { it == ClaimFormState.Editing(problem = LostFoundProblem.Offline) }
        assertEquals(0, sends)
        // The retry is a new tap on the same text, and this time the list is there.
        reads = mutableListOf(ok())
        c.send(text)
        c.await { it == ClaimFormState.Sent }
        assertEquals(1, sends)
    }

    @Test
    fun `a 409 with an open claim of mine on the object says so`() {
        reads = mutableListOf(ok(), ok(claim("c2")))
        send = { LostFoundResult.Failed(LostFoundProblem.Conflict) }
        val c = controller()
        c.send(text)
        c.await { it == ClaimFormState.AlreadyClaimed }
    }

    @Test
    fun `a 409 with no claim of mine on the object stays a plain refusal`() {
        reads = mutableListOf(ok(claim("c1", item = "other")))
        send = { LostFoundResult.Failed(LostFoundProblem.Conflict) }
        val c = controller()
        c.send(text)
        c.await { it is ClaimFormState.Editing }
        assertEquals(ClaimFormState.Editing(problem = LostFoundProblem.Conflict), c.state)
    }
}
