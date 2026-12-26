package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import co.edu.konradlorenz.kapp.data.lostfound.Arrival
import co.edu.konradlorenz.kapp.data.lostfound.HandInField
import co.edu.konradlorenz.kapp.data.lostfound.HandInForm
import co.edu.konradlorenz.kapp.data.lostfound.HandInIssue
import co.edu.konradlorenz.kapp.data.lostfound.HandInRequest
import co.edu.konradlorenz.kapp.data.lostfound.HandedInItem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.Page
import co.edu.konradlorenz.kapp.data.lostfound.handInArrival
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import java.time.Instant
import java.util.concurrent.TimeUnit

/** Where the hand-in form stands. What was typed lives in the screen; nothing here keeps the code. */
sealed interface HandInState {
    /** Ready to type or to send; [issues] are under their fields, [problem] is a refusal of the whole send. */
    data class Editing(
        val issues: Map<HandInField, HandInIssue> = emptyMap(),
        val problem: LostFoundProblem? = null,
    ) : HandInState

    data object Sending : HandInState

    /** The answer was lost and the hand-ins are being read again. */
    data object Checking : HandInState

    data object Sent : HandInState

    /** The list was read and the object is not in it: only now may the person send again. */
    data object NotSent : HandInState

    /** The list could not be read either: nothing is affirmed and nothing is offered to repeat. */
    data object Unsure : HandInState

    /** Too many wrong codes: nothing is accepted, even a right code, until the wait ends. */
    data object Waiting : HandInState
}

/**
 * Handing an object in. The form's own checks come first; the hand-ins are read before sending, and
 * a form whose list cannot be read is not sent (a lost answer could not be told apart later); a lost
 * answer is confirmed by reading them again, never taken for sent or for failed. The code's `403` is
 * one message whatever its cause, a `429` is a wait counted with the monotonic [nanos], and a `400`
 * goes under the field it names.
 */
class HandInController(
    private val scope: CoroutineScope,
    private val handIn: suspend (HandInRequest) -> LostFoundResult<HandedInItem>,
    private val firstPage: suspend () -> LostFoundResult<Page<HandedInItem>>,
    /** In the app `SystemClock.elapsedRealtimeNanos`: it keeps counting while the phone sleeps. */
    private val nanos: () -> Long,
) {
    var state by mutableStateOf<HandInState>(HandInState.Editing())
        private set

    /** Seconds left of a `429` wait, as state so the screen redraws; [tick] updates it. */
    var waitSeconds by mutableStateOf(0)
        private set

    /** The wait as it first arrived, so a screen reader says it once and not on every tick. */
    var announcedWait by mutableStateOf<Int?>(null)
        private set

    private var waitUntil = 0L

    /** What a send whose answer never came left behind: the ids read before it and the form it was. */
    private class Unresolved(val before: Set<String>, val form: HandInForm)

    private var unresolved: Unresolved? = null

    /** The person types again after a refusal or a failed check. */
    fun edit() {
        when (state) {
            HandInState.Sending, HandInState.Checking, HandInState.Sent, HandInState.Waiting, HandInState.Unsure -> Unit
            else -> state = HandInState.Editing()
        }
    }

    fun send(form: HandInForm, now: Instant = Instant.now()) {
        when (state) {
            // Unsure: the first send may have arrived and its code is spent, so a new one would be refused for an
            // object that is registered. `recheck` is the only way on.
            HandInState.Sending, HandInState.Checking, HandInState.Sent, HandInState.Waiting, HandInState.Unsure -> return
            else -> Unit
        }
        val issues = form.issues(now)
        if (issues.isNotEmpty()) {
            state = HandInState.Editing(issues = issues)
            return
        }
        state = HandInState.Sending
        scope.launch {
            // The same object as the unresolved attempt keeps that attempt's ids; another object forgets them.
            unresolved?.let { if (!it.form.isSameObjectAs(form)) unresolved = null }
            val current = when (val read = firstPage()) {
                is LostFoundResult.Ok -> read.value.items.map { it.id }.toSet()
                is LostFoundResult.Failed -> {
                    state = HandInState.Editing(problem = read.problem)
                    return@launch
                }
            }
            // The first attempt arrived after all: it is there, and nothing is sent again.
            unresolved?.let {
                if (!it.before.containsAll(current)) {
                    unresolved = null
                    state = HandInState.Sent
                    return@launch
                }
            }
            val before = unresolved?.before ?: current
            when (val result = handIn(form.request())) {
                is LostFoundResult.Ok -> {
                    unresolved = null
                    state = HandInState.Sent
                }
                is LostFoundResult.Failed -> refused(result.problem, before, form)
            }
        }
    }

    private suspend fun refused(problem: LostFoundProblem, before: Set<String>, form: HandInForm) {
        if (problem.outcomeUnknown) {
            state = HandInState.Checking
            settle(before, form)
            return
        }
        when (problem) {
            LostFoundProblem.CodeRejected ->
                // After a lost answer the "no" can be about a code the first send spent: read before saying it.
                if (unresolved != null) {
                    state = HandInState.Checking
                    settle(before, form, refusal = mapOf(HandInField.Code to HandInIssue.CodeRejected))
                } else {
                    state = HandInState.Editing(issues = mapOf(HandInField.Code to HandInIssue.CodeRejected))
                }
            is LostFoundProblem.Invalid -> {
                val field = HandInForm.fieldNamed(problem.field)
                state = if (field != null) {
                    HandInState.Editing(issues = mapOf(field to HandInIssue.Server(problem.message)))
                } else {
                    HandInState.Editing(problem = problem)
                }
            }
            is LostFoundProblem.Throttled -> {
                val seconds = problem.retryAfterSeconds
                if (seconds != null && seconds > 0) {
                    waitUntil = nanos() + TimeUnit.SECONDS.toNanos(seconds.toLong())
                    waitSeconds = seconds
                    announcedWait = seconds
                    state = HandInState.Waiting
                } else {
                    state = HandInState.Editing(problem = problem)
                }
            }
            else -> state = HandInState.Editing(problem = problem)
        }
    }

    /**
     * Reads the hand-ins again against the ids from before the unresolved send, and never sends: the way on
     * from "no sabemos". It ends in `Sent`, `NotSent` or `Unsure`.
     */
    fun recheck() {
        val kept = unresolved
        if (state != HandInState.Unsure || kept == null) return
        state = HandInState.Checking
        scope.launch { settle(kept.before, kept.form) }
    }

    /** Reads and decides. [refusal] is what a `403` said, shown if the object is still not there. */
    private suspend fun settle(before: Set<String>, form: HandInForm, refusal: Map<HandInField, HandInIssue>? = null) {
        val after = (firstPage() as? LostFoundResult.Ok)?.value?.items
        when (handInArrival(before, after)) {
            Arrival.Arrived -> {
                unresolved = null
                state = HandInState.Sent
            }
            Arrival.NotSeen -> {
                unresolved = Unresolved(before, form)
                state = if (refusal != null) HandInState.Editing(issues = refusal) else HandInState.NotSent
            }
            Arrival.Unknown -> {
                unresolved = Unresolved(before, form)
                state = HandInState.Unsure
            }
        }
    }

    /** Whole seconds left of the wait, never below zero. */
    fun secondsLeft(): Int {
        val left = waitUntil - nanos()
        return if (left <= 0) 0 else TimeUnit.NANOSECONDS.toSeconds(left + 999_999_999).toInt()
    }

    /** Called as the screen counts: when the wait is over the form can be sent again. */
    fun tick() {
        if (state != HandInState.Waiting) return
        waitSeconds = secondsLeft()
        if (waitSeconds == 0) state = HandInState.Editing()
    }
}
