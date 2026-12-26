package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import co.edu.konradlorenz.kapp.data.lostfound.HandedInItem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.Page
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

sealed interface HandedInListState {
    data object Loading : HandedInListState

    data class Loaded(
        val items: List<HandedInItem>,
        val nextCursor: String?,
        val loadingMore: Boolean = false,
        val moreProblem: LostFoundProblem? = null,
        /** Reading the list again failed, so what is shown may be out of date: the screen says so. */
        val staleProblem: LostFoundProblem? = null,
    ) : HandedInListState {
        /** Nothing shown and a read that failed: that is not "nothing handed in", it is not knowing. */
        val unreadable: Boolean get() = items.isEmpty() && staleProblem != null
    }

    data class Failed(val problem: LostFoundProblem) : HandedInListState
}

/**
 * Entregados: what the caller handed in, with where each stands. Empty is only a `200` with nothing
 * in it; a read that failed says so, and a failed refresh keeps what was shown with a notice that it
 * may be old. A "Ver más" that is still in flight when the first page is read again is dropped.
 */
class HandedInController(
    private val scope: CoroutineScope,
    private val loadPage: suspend (String?) -> LostFoundResult<Page<HandedInItem>>,
) {
    var list by mutableStateOf<HandedInListState>(HandedInListState.Loading)
        private set

    private var job: Job? = null

    /** Every time the tab opens, and a retry: the first page again. What was shown stays while it arrives. */
    fun start() {
        job?.cancel()
        if (list !is HandedInListState.Loaded) list = HandedInListState.Loading
        job = scope.launch {
            list = when (val result = loadPage(null)) {
                is LostFoundResult.Ok -> HandedInListState.Loaded(result.value.items, result.value.nextCursor)
                is LostFoundResult.Failed -> (list as? HandedInListState.Loaded)
                    // A "Ver más" this read cancelled must not stay loading for ever.
                    ?.copy(loadingMore = false, staleProblem = result.problem)
                    ?: HandedInListState.Failed(result.problem)
            }
        }
    }

    fun retry() = start()

    fun loadMore() {
        val current = list as? HandedInListState.Loaded ?: return
        val cursor = current.nextCursor ?: return
        if (current.loadingMore) return
        list = current.copy(loadingMore = true, moreProblem = null)
        job = scope.launch {
            val result = loadPage(cursor)
            val now = list as? HandedInListState.Loaded ?: return@launch
            list = when (result) {
                is LostFoundResult.Ok -> HandedInListState.Loaded(
                    items = (now.items + result.value.items).distinctBy { it.id },
                    nextCursor = result.value.nextCursor,
                    staleProblem = now.staleProblem,
                )
                is LostFoundResult.Failed -> now.copy(loadingMore = false, moreProblem = result.problem)
            }
        }
    }
}
