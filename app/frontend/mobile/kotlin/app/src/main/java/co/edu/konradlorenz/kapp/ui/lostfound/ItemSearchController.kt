package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import co.edu.konradlorenz.kapp.data.lostfound.Category
import co.edu.konradlorenz.kapp.data.lostfound.ItemFilter
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.Page
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
import co.edu.konradlorenz.kapp.data.map.Building
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * What Buscar shows. **Empty is only [Loaded] with no items**, which comes from a `200` with
 * `items: []`. Anything the app could not read is [Failed], with why: not knowing what is in
 * storage is not the same as there being nothing.
 */
sealed interface ItemListState {
    data object Loading : ItemListState

    /**
     * One or more pages. [nextCursor] goes back exactly as it came. A page that failed to arrive
     * keeps what was read and says why in [moreProblem].
     */
    data class Loaded(
        val items: List<PublicItem>,
        val nextCursor: String?,
        val loadingMore: Boolean = false,
        val moreProblem: LostFoundProblem? = null,
    ) : ItemListState

    data class Failed(val problem: LostFoundProblem) : ItemListState
}

/** The choices a filter offers, which the API gives: no category or building is written in the app. */
sealed interface Options<out T> {
    data object Loading : Options<Nothing>
    data class Ready<T>(val values: List<T>) : Options<T>
    data class Failed(val problem: LostFoundProblem) : Options<Nothing>
}

/**
 * Buscar, as the person drives it: opening, a filter, "Ver más". A cursor belongs to the filter
 * that produced it, so changing a filter starts again with none, and the older request is
 * cancelled the moment a newer one starts so a slow answer cannot replace a fresh one. The state
 * is Compose's, so a screen reads it directly.
 */
class ItemSearchController(
    private val scope: CoroutineScope,
    private val loadPage: suspend (ItemFilter, String?) -> LostFoundResult<Page<PublicItem>>,
    private val loadCategories: suspend () -> LostFoundResult<List<Category>>,
    private val loadBuildings: suspend () -> LostFoundResult<List<Building>>,
) {

    var filter by mutableStateOf(ItemFilter())
        private set

    var list by mutableStateOf<ItemListState>(ItemListState.Loading)
        private set

    var categories by mutableStateOf<Options<Category>>(Options.Loading)
        private set

    var buildings by mutableStateOf<Options<Building>>(Options.Loading)
        private set

    private var listJob: Job? = null

    /** Reads the list and the two filters' choices. Called once, when the screen opens. */
    fun start() {
        readList()
        readCategories()
        readBuildings()
    }

    fun setCategory(code: String?) = change(filter.copy(categoryCode = code))

    fun setBuilding(code: String?) = change(filter.copy(buildingCode = code))

    fun clearFilter() = change(ItemFilter())

    /** Reads the list again from its first page, with the filter as it is. */
    fun retry() = readList()

    fun retryCategories() = readCategories()

    fun retryBuildings() = readBuildings()

    /** Reads the next page, if there is one and none is being read. */
    fun loadMore() {
        val current = list as? ItemListState.Loaded ?: return
        val cursor = current.nextCursor ?: return
        if (current.loadingMore) return
        val asked = filter
        list = current.copy(loadingMore = true, moreProblem = null)
        listJob = scope.launch {
            list = when (val result = loadPage(asked, cursor)) {
                is LostFoundResult.Ok -> ItemListState.Loaded(
                    // A page could repeat an object if one moved while the list was open.
                    items = (current.items + result.value.items).distinctBy { it.id },
                    nextCursor = result.value.nextCursor,
                )
                is LostFoundResult.Failed -> current.copy(loadingMore = false, moreProblem = result.problem)
            }
        }
    }

    private fun change(next: ItemFilter) {
        if (next == filter) return
        filter = next
        readList()
    }

    private fun readList() {
        listJob?.cancel()
        list = ItemListState.Loading
        val asked = filter
        listJob = scope.launch {
            list = when (val result = loadPage(asked, null)) {
                is LostFoundResult.Ok -> ItemListState.Loaded(result.value.items, result.value.nextCursor)
                is LostFoundResult.Failed -> ItemListState.Failed(result.problem)
            }
        }
    }

    private fun readCategories() {
        categories = Options.Loading
        scope.launch {
            categories = when (val result = loadCategories()) {
                is LostFoundResult.Ok -> Options.Ready(result.value)
                is LostFoundResult.Failed -> Options.Failed(result.problem)
            }
        }
    }

    private fun readBuildings() {
        buildings = Options.Loading
        scope.launch {
            buildings = when (val result = loadBuildings()) {
                is LostFoundResult.Ok -> Options.Ready(result.value)
                is LostFoundResult.Failed -> Options.Failed(result.problem)
            }
        }
    }
}
