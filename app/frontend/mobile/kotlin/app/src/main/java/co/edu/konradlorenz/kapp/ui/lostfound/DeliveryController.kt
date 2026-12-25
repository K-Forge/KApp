package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import co.edu.konradlorenz.kapp.data.lostfound.DeliveryWindow
import co.edu.konradlorenz.kapp.data.lostfound.IssuedCode
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import java.util.concurrent.TimeUnit

sealed interface DeliveryState {
    /** Nothing asked, or the code was dropped: there is no code anywhere. */
    data object Idle : DeliveryState

    data object Requesting : DeliveryState

    /** Only after a `201`. [arrivedAtNanos] is the monotonic clock when the answer came. */
    class Shown(val issued: IssuedCode, val leftOnArrivalNanos: Long, val arrivedAtNanos: Long) : DeliveryState {
        override fun toString() = "Shown"
    }

    /** The time ran out: the code is gone and a new one has to be asked for. */
    data object Expired : DeliveryState

    /** A `409`: the claim is not confirmed, so there is no code and none is shown. */
    data object NotConfirmed : DeliveryState

    data class Refused(val problem: LostFoundProblem) : DeliveryState
}

/**
 * The delivery code of one claim, shown only after a `201` and only for as long as it lasts. The
 * countdown is measured with the monotonic clock [nanos] from the moment the answer arrived, with
 * the time left taken from the server's own clock, so the phone's date does not matter. The code is
 * dropped when it expires, when [clear] is called (the screen leaves or goes to the background),
 * and when the controller is. It is never kept anywhere else.
 */
class DeliveryController(
    private val scope: CoroutineScope,
    private val issue: suspend (String) -> LostFoundResult<IssuedCode>,
    /**
     * A monotonic clock that keeps counting while the phone sleeps: in the app it is
     * `SystemClock.elapsedRealtimeNanos`. `System.nanoTime` stops in deep sleep, which would make a
     * code look alive longer than it is, so there is no default: the caller says which.
     */
    private val nanos: () -> Long,
) {
    var state by mutableStateOf<DeliveryState>(DeliveryState.Idle)
        private set

    /**
     * Whole seconds left of the shown code, as state: [secondsLeft] reads a clock Compose cannot see,
     * so the screen reads this one, which [tick] updates every second and makes it recompose.
     */
    var seconds by mutableStateOf(0L)
        private set

    /** Asks for a code. A second tap while one is being asked for does nothing; asking again after one is shown issues a new one and the old one stops working. */
    fun request(claimId: String) {
        if (state == DeliveryState.Requesting) return
        state = DeliveryState.Requesting
        val mine = ++generation
        job = scope.launch {
            val result = issue(claimId)
            // The person left while it was in flight: that answer is not theirs to see any more.
            if (mine != generation) return@launch
            state = when (result) {
                is LostFoundResult.Ok -> DeliveryState.Shown(
                    issued = result.value,
                    leftOnArrivalNanos = DeliveryWindow.leftOnArrival(result.value.expiresAt, result.value.serverTime).toNanos(),
                    arrivedAtNanos = nanos(),
                ).also { seconds = DeliveryWindow.leftOnArrival(result.value.expiresAt, result.value.serverTime).seconds }
                is LostFoundResult.Failed ->
                    if (result.problem == LostFoundProblem.Conflict) DeliveryState.NotConfirmed
                    else DeliveryState.Refused(result.problem)
            }
        }
    }

    private var generation = 0
    private var job: Job? = null

    /** Whole seconds left of the shown code, never below zero, or `null` when none is shown. */
    fun secondsLeft(): Long? {
        val shown = state as? DeliveryState.Shown ?: return null
        val left = shown.leftOnArrivalNanos - (nanos() - shown.arrivedAtNanos)
        return if (left <= 0) 0 else TimeUnit.NANOSECONDS.toSeconds(left + 999_999_999)
    }

    /** Called as the screen counts: when the time is up the code is dropped. */
    fun tick() {
        if (state !is DeliveryState.Shown) return
        val left = secondsLeft() ?: 0
        seconds = left
        if (left == 0L) state = DeliveryState.Expired
    }

    /**
     * Drops the code: the screen is leaving or going to the background. A request still in flight
     * is dropped too, so its answer can never put a code on a screen that is no longer there.
     */
    fun clear() {
        generation++
        job?.cancel()
        job = null
        if (state != DeliveryState.Idle && state != DeliveryState.NotConfirmed && state !is DeliveryState.Refused) {
            state = DeliveryState.Idle
        }
    }
}
