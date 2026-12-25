package co.edu.konradlorenz.kapp.ui.directions

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import co.edu.konradlorenz.kapp.KAppApplication
import co.edu.konradlorenz.kapp.data.map.DirectionsOutcome
import co.edu.konradlorenz.kapp.data.schedule.ClassRef
import co.edu.konradlorenz.kapp.data.schedule.RoomDirections
import co.edu.konradlorenz.kapp.data.schedule.RoomDirectionsLoader
import co.edu.konradlorenz.kapp.data.schedule.SpaceRef
import co.edu.konradlorenz.kapp.ui.map.floor.MapStyle
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * "Cómo llegar": where a room is, asked of the map when the screen opens and again on a retry. What
 * room is [ask]'s business - a class's or a search result's - so one screen serves both.
 */
class RoomDirectionsViewModel(
    private val ask: suspend () -> RoomDirections,
    val style: MapStyle,
    /** The steps to the room, or `null` when there is no room and building to ask for (a class without them). */
    private val askSteps: (suspend (stepFree: Boolean) -> DirectionsOutcome)? = null,
) : ViewModel() {

    /** `null` while the steps are being read, or when there is nothing to ask. */
    var steps by mutableStateOf<DirectionsOutcome?>(null)
        private set

    /** The "Sin escaleras" switch. */
    var stepFree by mutableStateOf(false)
        private set

    val hasSteps get() = askSteps != null

    private var stepsJob: Job? = null

    var state by mutableStateOf<RoomDirections>(RoomDirections.Loading)
        private set

    private var job: Job? = null

    init {
        load()
    }

    fun retry() {
        state = RoomDirections.Loading
        load()
    }

    fun changeStepFree(on: Boolean) {
        stepFree = on
        loadSteps()
    }

    fun retrySteps() = loadSteps()

    private fun loadSteps() {
        val ask = askSteps ?: return
        stepsJob?.cancel()
        steps = null
        stepsJob = viewModelScope.launch { steps = ask(stepFree) }
    }

    private fun load() {
        job?.cancel()
        job = viewModelScope.launch { state = ask() }
        loadSteps()
    }

    companion object {
        fun factory(ref: ClassRef) = factory(ref.room, ref.buildingCode) { it.load(ref) }

        fun factory(space: SpaceRef) = factory(space.code, space.buildingCode) { it.load(space.code, space.buildingCode) }

        private fun factory(room: String?, building: String?, ask: suspend (RoomDirectionsLoader) -> RoomDirections) = viewModelFactory {
            initializer {
                val app = this[APPLICATION_KEY] as KAppApplication
                val style = app.assets.open(MapStyle.ASSET).bufferedReader().use { MapStyle.parse(it.readText()) }
                val steps: (suspend (Boolean) -> DirectionsOutcome)? = if (room != null && building != null) {
                    { stepFree -> app.container.directions.load(room, building, stepFree = stepFree) }
                } else {
                    null
                }
                RoomDirectionsViewModel({ ask(app.container.roomDirections) }, style, steps)
            }
        }
    }
}
