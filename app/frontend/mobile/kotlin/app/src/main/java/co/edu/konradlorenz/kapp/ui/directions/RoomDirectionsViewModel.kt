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
) : ViewModel() {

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

    private fun load() {
        job?.cancel()
        job = viewModelScope.launch { state = ask() }
    }

    companion object {
        fun factory(ref: ClassRef) = factory { it.load(ref) }

        fun factory(space: SpaceRef) = factory { it.load(space.code, space.buildingCode) }

        private fun factory(ask: suspend (RoomDirectionsLoader) -> RoomDirections) = viewModelFactory {
            initializer {
                val app = this[APPLICATION_KEY] as KAppApplication
                val style = app.assets.open(MapStyle.ASSET).bufferedReader().use { MapStyle.parse(it.readText()) }
                RoomDirectionsViewModel({ ask(app.container.roomDirections) }, style)
            }
        }
    }
}
