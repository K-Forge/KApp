package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import co.edu.konradlorenz.kapp.data.lostfound.Arrival
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.MyClaim
import co.edu.konradlorenz.kapp.data.lostfound.Page
import co.edu.konradlorenz.kapp.data.lostfound.claimArrival
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** Where the claim form stands. The text lives in the screen; nothing here keeps it. */
sealed interface ClaimFormState {
    /** Ready to type or to send. [tooShort] and [tooLong] are the form's own checks; [problem] is a refusal. */
    data class Editing(
        val tooShort: Boolean = false,
        val tooLong: Boolean = false,
        val problem: LostFoundProblem? = null,
    ) : ClaimFormState

    data object Sending : ClaimFormState

    /** The answer was lost and the lists are being read again. */
    data object Checking : ClaimFormState

    /** It is there: from the answer, or from the list read after a lost answer. */
    data object Sent : ClaimFormState

    /** The list was read and the claim is not in it: only now may the person try again. */
    data object NotSent : ClaimFormState

    /** A second send met a `409` and the list shows an open claim of the caller on this object. */
    data object AlreadyClaimed : ClaimFormState

    /** The list could not be read either: nothing is affirmed and nothing is offered to repeat. */
    data object Unsure : ClaimFormState
}

/**
 * Claiming one object. The contract's own limits are checked before anything is sent, a second tap
 * while one send runs is ignored, and an answer that never came is not taken for a failure:
 * the caller's claims are read again, and only a list that was read and does not hold the new claim
 * lets the person send again.
 */
class ClaimController(
    private val scope: CoroutineScope,
    private val itemId: String,
    private val claim: suspend (String, String) -> LostFoundResult<MyClaim>,
    private val firstPage: suspend () -> LostFoundResult<Page<MyClaim>>,
) {
    var state by mutableStateOf<ClaimFormState>(ClaimFormState.Editing())
        private set

    /** The person is typing again after a refusal or a failed check. */
    fun edit() {
        if (state is ClaimFormState.Sending || state is ClaimFormState.Checking) return
        if (state !is ClaimFormState.Sent) state = ClaimFormState.Editing()
    }

    fun send(description: String) {
        if (state is ClaimFormState.Sending || state is ClaimFormState.Checking || state is ClaimFormState.Sent) return
        val text = description.trim()
        if (text.length < MIN) {
            state = ClaimFormState.Editing(tooShort = true)
            return
        }
        if (text.length > MAX) {
            state = ClaimFormState.Editing(tooLong = true)
            return
        }
        state = ClaimFormState.Sending
        scope.launch {
            // What is there now, so a claim that arrives with a lost answer can be told from an old one.
            // If this cannot be read nothing has been sent, so nothing is: the text stays and the person retries.
            val before = when (val read = firstPage()) {
                is LostFoundResult.Ok -> read.value.items.map { it.id }.toSet()
                is LostFoundResult.Failed -> {
                    state = ClaimFormState.Editing(problem = read.problem)
                    return@launch
                }
            }
            state = when (val result = claim(itemId, text)) {
                is LostFoundResult.Ok -> ClaimFormState.Sent
                is LostFoundResult.Failed ->
                    if (result.problem.outcomeUnknown) {
                        state = ClaimFormState.Checking
                        val after = (firstPage() as? LostFoundResult.Ok)?.value?.items
                        when (claimArrival(itemId, before, after)) {
                            Arrival.Arrived -> ClaimFormState.Sent
                            Arrival.NotSeen -> ClaimFormState.NotSent
                            Arrival.Unknown -> ClaimFormState.Unsure
                        }
                    } else if (result.problem == LostFoundProblem.Conflict) {
                        // A send that arrived late can make the retry a 409: say so, not a bare refusal.
                        val mine = (firstPage() as? LostFoundResult.Ok)?.value?.items
                        if (mine?.any { it.item.id == itemId && it.state.open } == true) {
                            ClaimFormState.AlreadyClaimed
                        } else {
                            ClaimFormState.Editing(problem = result.problem)
                        }
                    } else {
                        ClaimFormState.Editing(problem = result.problem)
                    }
            }
        }
    }

    companion object {
        /** The contract's `minLength` and `maxLength` of a claim's description. */
        const val MIN = 10
        const val MAX = 500
    }
}
