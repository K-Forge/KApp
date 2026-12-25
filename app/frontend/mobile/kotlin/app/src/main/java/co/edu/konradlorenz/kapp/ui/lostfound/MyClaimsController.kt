package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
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
    ) : ClaimListState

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
            list = when (val result = loadPage(cursor)) {
                is LostFoundResult.Ok -> ClaimListState.Loaded(
                    claims = (current.claims + result.value.items).distinctBy { it.id },
                    nextCursor = result.value.nextCursor,
                )
                is LostFoundResult.Failed -> current.copy(loadingMore = false, moreProblem = result.problem)
            }
        }
    }

    fun retire(claimId: String) {
        if (claimId in retiring) return
        retiring = retiring + claimId
        cancelNote = null
        scope.launch {
            when (val result = cancel(claimId)) {
                is LostFoundResult.Ok -> replace(result.value)
                is LostFoundResult.Failed -> {
                    // Whatever the refusal, what the claim is now is what the server says.
                    cancelNote = CancelNote(result.problem)
                    read(keepNote = true)
                }
            }
            retiring = retiring - claimId
        }
    }

    private fun replace(updated: MyClaim) {
        val current = list as? ClaimListState.Loaded ?: return
        list = current.copy(claims = current.claims.map { if (it.id == updated.id) updated else it })
    }

    private fun read(keepNote: Boolean = false) {
        listJob?.cancel()
        if (!keepNote) cancelNote = null
        if (list !is ClaimListState.Loaded) list = ClaimListState.Loading
        listJob = scope.launch {
            list = when (val result = loadPage(null)) {
                is LostFoundResult.Ok -> ClaimListState.Loaded(result.value.items, result.value.nextCursor)
                is LostFoundResult.Failed -> (list as? ClaimListState.Loaded) ?: ClaimListState.Failed(result.problem)
            }
        }
    }
}

/** A retire that did not go through, with the problem that stopped it. */
data class CancelNote(val problem: LostFoundProblem)
