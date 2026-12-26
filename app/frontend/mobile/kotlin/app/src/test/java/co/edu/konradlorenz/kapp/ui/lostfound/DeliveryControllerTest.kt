package co.edu.konradlorenz.kapp.ui.lostfound

import co.edu.konradlorenz.kapp.data.lostfound.IssuedCode
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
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
import java.time.Duration
import java.time.Instant
import java.util.concurrent.TimeUnit

/** The delivery code is shown after a 201 only, counts down with the monotonic clock, and is dropped when it ends. */
class DeliveryControllerTest {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    @After
    fun stop() = scope.cancel()

    private var now = 0L
    private var asked = 0
    private val serverNow = Instant.parse("2026-12-23T17:05:00Z")
    private var answer: suspend () -> LostFoundResult<IssuedCode> = {
        LostFoundResult.Ok(IssuedCode("6BTH4WNC", serverNow.plus(Duration.ofMinutes(10)), serverNow))
    }

    private fun controller() = DeliveryController(scope, { asked++; answer() }, nanos = { now })

    private fun wait(done: () -> Boolean) = runBlocking { withTimeout(3000) { while (!done()) delay(5) } }

    private fun minutes(m: Long) = TimeUnit.MINUTES.toNanos(m)

    @Test
    fun `nothing is shown before a 201`() {
        val c = controller()
        assertEquals(DeliveryState.Idle, c.state)
        assertNull(c.secondsLeft())
    }

    @Test
    fun `a 409 shows no code`() {
        answer = { LostFoundResult.Failed(LostFoundProblem.Conflict) }
        val c = controller()
        c.request("c1")
        wait { c.state == DeliveryState.NotConfirmed }
        assertNull(c.secondsLeft())
    }

    @Test
    fun `any other failure is a refusal with its reason`() {
        answer = { LostFoundResult.Failed(LostFoundProblem.Offline) }
        val c = controller()
        c.request("c1")
        wait { c.state is DeliveryState.Refused }
        assertEquals(DeliveryState.Refused(LostFoundProblem.Offline), c.state)
    }

    @Test
    fun `the countdown runs on the monotonic clock from the answer, with the server's ten minutes`() {
        val c = controller()
        c.request("c1")
        wait { c.state is DeliveryState.Shown }
        assertEquals(600L, c.secondsLeft())
        now += TimeUnit.SECONDS.toNanos(90)
        assertEquals(510L, c.secondsLeft())
        now += minutes(8) + TimeUnit.SECONDS.toNanos(30)
        assertEquals(0L, c.secondsLeft())
        c.tick()
        assertEquals(DeliveryState.Expired, c.state)
    }

    @Test
    fun `a phone clock one hour ahead does not expire a fresh code`() {
        // The code arrives on a phone whose date is an hour ahead of the server's. The window is the
        // difference of the server's own two timestamps, so the phone's date is not even an input.
        val phoneNow = serverNow.plus(Duration.ofHours(1))
        answer = { LostFoundResult.Ok(IssuedCode("6BTH4WNC", serverNow.plus(Duration.ofMinutes(10)), serverNow)) }
        val c = controller()
        c.request("c1")
        wait { c.state is DeliveryState.Shown }
        assertTrue(phoneNow.isAfter(serverNow.plus(Duration.ofMinutes(10))))
        assertEquals(600L, c.secondsLeft())
        c.tick()
        assertTrue(c.state is DeliveryState.Shown)
    }

    @Test
    fun `an answer without the server's date still counts the contract's ten minutes`() {
        answer = { LostFoundResult.Ok(IssuedCode("6BTH4WNC", serverNow.plus(Duration.ofMinutes(10)), null)) }
        val c = controller()
        c.request("c1")
        wait { c.state is DeliveryState.Shown }
        assertEquals(600L, c.secondsLeft())
    }

    @Test
    fun `leaving drops the code`() {
        val c = controller()
        c.request("c1")
        wait { c.state is DeliveryState.Shown }
        c.clear()
        assertEquals(DeliveryState.Idle, c.state)
        assertNull(c.secondsLeft())
    }

    @Test
    fun `a double tap asks once`() {
        val gate = CompletableDeferred<Unit>()
        answer = { gate.await(); LostFoundResult.Failed(LostFoundProblem.Conflict) }
        val c = controller()
        c.request("c1")
        wait { c.state == DeliveryState.Requesting }
        c.request("c1")
        gate.complete(Unit)
        wait { c.state == DeliveryState.NotConfirmed }
        assertEquals(1, asked)
    }

    @Test
    fun `asking again after it expired issues a new code`() {
        val c = controller()
        c.request("c1")
        wait { c.state is DeliveryState.Shown }
        now += minutes(11)
        c.tick()
        assertEquals(DeliveryState.Expired, c.state)
        c.request("c1")
        wait { c.state is DeliveryState.Shown }
        assertEquals(2, asked)
        assertEquals(600L, c.secondsLeft())
    }

    @Test
    fun `leaving while the code is being asked for drops the answer that arrives later`() {
        val gate = CompletableDeferred<Unit>()
        answer = { gate.await(); LostFoundResult.Ok(IssuedCode("6BTH4WNC", serverNow.plus(Duration.ofMinutes(10)), serverNow)) }
        val c = controller()
        c.request("c1")
        wait { c.state == DeliveryState.Requesting }
        c.clear()
        assertEquals(DeliveryState.Idle, c.state)
        gate.complete(Unit)
        runBlocking { delay(150) }
        assertEquals(DeliveryState.Idle, c.state)
        assertNull(c.secondsLeft())
    }

    @Test
    fun `an old answer that comes after a new request does not count, only the new one`() {
        val first = CompletableDeferred<IssuedCode>()
        val second = CompletableDeferred<IssuedCode>()
        // Each call takes the answer of its own number: the first call is the one that is cleared.
        val answers = listOf(first, second)
        answer = { LostFoundResult.Ok(answers[asked - 1].await()) }
        val c = controller()
        c.request("c1")
        // The first call must have gone out before clearing, or it never takes its place in the queue.
        wait { asked == 1 }
        c.clear()
        c.request("c1")
        wait { asked == 2 }
        second.complete(IssuedCode("22222222", serverNow.plus(Duration.ofMinutes(10)), serverNow))
        wait { c.state is DeliveryState.Shown }
        first.complete(IssuedCode("11111111", serverNow.plus(Duration.ofMinutes(10)), serverNow))
        runBlocking { delay(150) }
        assertEquals("22222222", (c.state as DeliveryState.Shown).issued.code)
    }

    @Test
    fun `the seconds shown go down with each tick so the screen has something to recompose on`() {
        val c = controller()
        c.request("c1")
        wait { c.state is DeliveryState.Shown }
        assertEquals(600L, c.seconds)
        now += TimeUnit.SECONDS.toNanos(1)
        c.tick()
        assertEquals(599L, c.seconds)
        now += TimeUnit.SECONDS.toNanos(59)
        c.tick()
        assertEquals(540L, c.seconds)
    }
}
