package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import co.edu.konradlorenz.kapp.KAppApplication
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundRepository
import co.edu.konradlorenz.kapp.data.map.Building

/** Holds Buscar's controller for as long as the screen is on the stack, and reads once when it opens. */
class LostFoundViewModel(repository: LostFoundRepository, buildings: suspend () -> List<Building>) : ViewModel() {

    val search = ItemSearchController(
        scope = viewModelScope,
        loadPage = { filter, cursor -> repository.items(filter, cursor) },
        loadCategories = { repository.categories() },
        loadBuildings = { repository.attempt { buildings() } },
    ).also { it.start() }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                val container = (this[APPLICATION_KEY] as KAppApplication).container
                LostFoundViewModel(container.lostFound, container.api.map::buildings)
            }
        }
    }
}
