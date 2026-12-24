package co.edu.konradlorenz.kapp.ui.map.search

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import co.edu.konradlorenz.kapp.data.map.CampusSearch
import co.edu.konradlorenz.kapp.data.map.SearchOutcome
import co.edu.konradlorenz.kapp.data.map.SearchResult
import co.edu.konradlorenz.kapp.data.map.SpaceType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** What the search shows under its field. */
sealed interface SearchState {
    /** Nothing is being looked for: Mapa shows its buildings. */
    data object Idle : SearchState

    /** One character is typed: not enough to ask with, and said so rather than left blank. */
    data object TooShort : SearchState

    data object Loading : SearchState

    /** [total] counts every page. A page that failed to arrive leaves what was read and says so in [moreFailed]. */
    data class Results(
        val items: List<SearchResult>,
        val total: Int,
        val hasMore: Boolean,
        /** The last page read, from 0. Not worked out from [items]: repeated results are dropped when pages join. */
        val page: Int = 0,
        val loadingMore: Boolean = false,
        val moreFailed: Boolean = false,
    ) : SearchState

    /** A normal answer: the API found nothing for these words. */
    data object Empty : SearchState

    data object Offline : SearchState
    data object Failed : SearchState
}

/**
 * Mapa's search, as the person drives it: typing, a shortcut, scrolling to the end. It asks only
 * once typing pauses for [pause] milliseconds, only with at least two characters, and an older
 * request is cancelled the moment a newer one starts, so a slow answer can never replace a fresh
 * one. The state is Compose's, so a screen reads it directly.
 */
class CampusSearchController(
    private val scope: CoroutineScope,
    private val search: CampusSearch,
    private val pause: Long = PAUSE_MILLIS,
) {

    /** What is in the field, exactly as typed. */
    var query by mutableStateOf("")
        private set

    /** The shortcut that is on, by type code. */
    var type by mutableStateOf<String?>(null)
        private set

    var state by mutableStateOf<SearchState>(SearchState.Idle)
        private set

    var shortcuts by mutableStateOf<List<SearchShortcut>>(emptyList())
        private set

    private var job: Job? = null

    /** What the next request asks with, or `null` when there is nothing to ask. */
    private val asked: Pair<String?, String?>?
        get() {
            val words = CampusSearch.normalise(query)
            return if (words == null && type == null) null else words to type
        }

    fun onQuery(text: String) {
        query = text
        run(wait = true)
    }

    /**
     * Turns the shortcut [typeCode] on, or off when it was on. Turning one on means "show me all of
     * these", so what was typed is cleared; typing afterwards narrows within the type.
     */
    fun toggle(typeCode: String) {
        type = if (type == typeCode) null else typeCode
        if (type != null) query = ""
        run(wait = false)
    }

    fun clear() {
        query = ""
        type = null
        run(wait = false)
    }

    fun retry() = run(wait = false)

    /** Reads the next page, if there is one and it is not being read already. */
    fun loadMore() {
        val current = state as? SearchState.Results ?: return
        if (!current.hasMore || current.loadingMore) return
        val (words, kind) = asked ?: return
        state = current.copy(loadingMore = true, moreFailed = false)
        val page = current.page + 1
        job = scope.launch {
            state = when (val outcome = search.search(words, kind, page)) {
                is SearchOutcome.Found -> SearchState.Results(
                    // The server breaks ties by `code`, which repeats across buildings, so a result can
                    // come in two pages; a list with the same key twice would crash.
                    items = (current.items + outcome.results).distinctBy { it.buildingCode to it.code },
                    total = outcome.total,
                    hasMore = outcome.hasMore,
                    page = page,
                )
                else -> current.copy(loadingMore = false, moreFailed = true)
            }
        }
    }

    /** Reads the catalogue of types once, for the shortcuts. [toShortcuts] says which of them are one. */
    fun loadShortcuts(toShortcuts: (List<SpaceType>) -> List<SearchShortcut>) {
        if (shortcuts.isNotEmpty()) return
        scope.launch { search.types()?.let { shortcuts = toShortcuts(it) } }
    }

    private fun run(wait: Boolean) {
        job?.cancel()
        val (words, kind) = asked ?: run {
            state = if (query.trim().isNotEmpty()) SearchState.TooShort else SearchState.Idle
            return
        }
        state = SearchState.Loading
        job = scope.launch {
            if (wait) delay(pause)
            state = when (val outcome = search.search(words, kind, 0)) {
                is SearchOutcome.Found ->
                    if (outcome.results.isEmpty()) {
                        SearchState.Empty
                    } else {
                        SearchState.Results(outcome.results, outcome.total, outcome.hasMore)
                    }
                SearchOutcome.Offline -> SearchState.Offline
                SearchOutcome.Failed -> SearchState.Failed
            }
        }
    }

    companion object {
        /** How long typing has to stop before a request is made. */
        const val PAUSE_MILLIS = 350L
    }
}
