package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import co.edu.konradlorenz.kapp.KAppApplication
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundRepository
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
import co.edu.konradlorenz.kapp.data.map.Building

/** Holds the controllers for as long as the screen is on the stack; Buscar reads once when it opens. */
class LostFoundViewModel(private val repository: LostFoundRepository, buildings: suspend () -> List<Building>) : ViewModel() {

    val search = ItemSearchController(
        scope = viewModelScope,
        loadPage = { filter, cursor -> repository.items(filter, cursor) },
        loadCategories = { repository.categories() },
        loadBuildings = { repository.attempt { buildings() } },
    ).also { it.start() }

    val claims = MyClaimsController(
        scope = viewModelScope,
        loadPage = { cursor -> repository.myClaims(cursor) },
        cancel = { id -> repository.cancelClaim(id) },
    )

    /** 0 is Buscar, 1 is Mis reclamos. */
    var tab by mutableIntStateOf(0)
        private set

    /** The object whose claim form is open, and its controller. Nothing here keeps the text. */
    var claiming by mutableStateOf<PublicItem?>(null)
        private set

    var claimForm by mutableStateOf<ClaimController?>(null)
        private set

    private var claimsRead = false

    fun showSearch() {
        tab = 0
    }

    fun showClaims() {
        tab = 1
        if (!claimsRead) {
            claimsRead = true
            claims.start()
        }
    }

    fun openClaim(item: PublicItem) {
        claiming = item
        claimForm = ClaimController(
            scope = viewModelScope,
            itemId = item.id,
            claim = { id, description -> repository.claim(id, description) },
            firstPage = { repository.myClaims(null) },
        )
    }

    /** Closes the form. A claim that went through, or may have, sends the person to read their list. */
    fun closeClaim(seeClaims: Boolean = false) {
        claiming = null
        claimForm = null
        if (seeClaims) {
            tab = 1
            claimsRead = true
            claims.start()
        }
    }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                val container = (this[APPLICATION_KEY] as KAppApplication).container
                LostFoundViewModel(container.lostFound, container.api.map::buildings)
            }
        }
    }
}
