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
import co.edu.konradlorenz.kapp.ui.map.floor.MapStyle
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** "Cómo llegar": where [ref]'s room is, asked of the map when the screen opens and again on a retry. */
class RoomDirectionsViewModel(
    private val loader: RoomDirectionsLoader,
    private val ref: ClassRef,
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
        job = viewModelScope.launch { state = loader.load(ref) }
    }

    companion object {
        fun factory(ref: ClassRef) = viewModelFactory {
            initializer {
                val app = this[APPLICATION_KEY] as KAppApplication
                val style = app.assets.open(MapStyle.ASSET).bufferedReader().use { MapStyle.parse(it.readText()) }
                RoomDirectionsViewModel(app.container.roomDirections, ref, style)
            }
        }
    }
}
