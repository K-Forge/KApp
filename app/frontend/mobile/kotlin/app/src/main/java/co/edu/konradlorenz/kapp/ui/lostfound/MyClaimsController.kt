package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import co.edu.konradlorenz.kapp.data.lostfound.ClaimState
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.MyClaim
import co.edu.konradlorenz.kapp.data.lostfound.Page
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

sealed interface ClaimListState {
    data object Loading : ClaimListState

    data class Loaded(
        val claims: List<MyClaim>,
        val nextCursor: String?,
        val loadingMore: Boolean = false,
        val moreProblem: LostFoundProblem? = null,
        /** Reading the list again failed, so what is shown may be out of date: the screen says so. */
        val staleProblem: LostFoundProblem? = null,
    ) : ClaimListState {
        /** No claims and a read that failed: that is not "no claims", it is not knowing. */
        val unreadable: Boolean get() = claims.isEmpty() && staleProblem != null
    }

    data class Failed(val problem: LostFoundProblem) : ClaimListState
}

/**
 * Mis reclamos: the list, and retiring a claim. Empty is only a `200` with no claims. A retire that
 * is refused, or whose answer was lost, is followed by reading the list again, so the screen
 * shows where the claim really stands before it says anything about it.
 */
class MyClaimsController(
    private val scope: CoroutineScope,
    private val loadPage: suspend (String?) -> LostFoundResult<Page<MyClaim>>,
    private val cancel: suspend (String) -> LostFoundResult<MyClaim>,
) {
    var list by mutableStateOf<ClaimListState>(ClaimListState.Loading)
        private set

    /** Claims being retired: a second tap on one of them does nothing. */
    var retiring by mutableStateOf<Set<String>>(emptySet())
        private set

    /** Why the last retire did not go through, or `null`. [CancelNote] says what the list shows now. */
    var cancelNote by mutableStateOf<CancelNote?>(null)
        private set

    private var listJob: Job? = null

    /** The read of the first page, apart from a "Ver más": a retire drops the first and keeps the second. */
    private var readJob: Job? = null

    fun start() = read()

    fun retry() = read()

    fun dismissNote() {
        cancelNote = null
    }

    fun loadMore() {
        val current = list as? ClaimListState.Loaded ?: return
        val cursor = current.nextCursor ?: return
        if (current.loadingMore) return
        list = current.copy(loadingMore = true, moreProblem = null)
        listJob = scope.launch {
            val result = loadPage(cursor)
            // The list as it is now: a retire may have changed a claim while the page was coming.
            val now = list as? ClaimListState.Loaded ?: return@launch
            list = when (result) {
                is LostFoundResult.Ok -> ClaimListState.Loaded(
                    claims = (now.claims + result.value.items).distinctBy { it.id },
                    nextCursor = result.value.nextCursor,
                    staleProblem = now.staleProblem,
                )
                is LostFoundResult.Failed -> now.copy(loadingMore = false, moreProblem = result.problem)
            }
        }
    }

    fun retire(claimId: String) {
        if (claimId in retiring) return
        retiring = retiring + claimId
        cancelNote = null
        scope.launch {
            when (val result = cancel(claimId)) {
                is LostFoundResult.Ok -> {
                    // A read that left before this retire may arrive after it and draw the claim pending again.
                    // Dropping it also drops what it brought of the other claims, so one that was under way is
                    // replaced by a new read, which leaves after the retire and cannot bring the claim back.
                    val reading = readJob?.isActive == true
                    readJob?.cancel()
                    replace(result.value)
                    if (reading) read()
                }
                is LostFoundResult.Failed -> {
                    // Whatever the refusal, what the claim is now is what the server says.
                    listJob?.cancel()
                    refresh()
                    val arrived = result.problem.outcomeUnknown &&
                        (list as? ClaimListState.Loaded)?.claims?.any { it.id == claimId && it.state == ClaimState.Cancelled } == true
                    cancelNote = if (arrived) null else CancelNote(result.problem)
                }
            }
            retiring = retiring - claimId
        }
    }

    private fun replace(updated: MyClaim) {
        val current = list as? ClaimListState.Loaded ?: return
        list = current.copy(claims = current.claims.map { if (it.id == updated.id) updated else it })
    }

    private fun read() {
        listJob?.cancel()
        cancelNote = null
        if (list !is ClaimListState.Loaded) list = ClaimListState.Loading
        listJob = scope.launch { refresh() }
        readJob = listJob
    }

    /** Reads the first page and shows it; a failure keeps what was shown, and says it may be old. */
    private suspend fun refresh() {
        val result = loadPage(null)
        list = when (result) {
            is LostFoundResult.Ok -> ClaimListState.Loaded(result.value.items, result.value.nextCursor)
            is LostFoundResult.Failed -> (list as? ClaimListState.Loaded)
                // A "Ver más" this read cancelled must not stay loading for ever.
                ?.copy(loadingMore = false, staleProblem = result.problem)
                ?: ClaimListState.Failed(result.problem)
        }
    }
}

/** A retire that did not go through, with the problem that stopped it. */
data class CancelNote(val problem: LostFoundProblem)
