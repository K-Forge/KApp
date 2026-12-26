package co.edu.konradlorenz.kapp.ui.lostfound

import android.os.SystemClock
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
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundResult
import co.edu.konradlorenz.kapp.data.lostfound.MyClaim
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
import co.edu.konradlorenz.kapp.data.map.Building
import co.edu.konradlorenz.kapp.data.map.FloorSpace

/** Holds the controllers for as long as the screen is on the stack; Buscar reads once when it opens. */
class LostFoundViewModel(
    private val repository: LostFoundRepository,
    buildings: suspend () -> List<Building>,
    private val floorSpaces: suspend (building: String, floor: String) -> List<FloorSpace>,
) : ViewModel() {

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

    val handedIn = HandedInController(
        scope = viewModelScope,
        loadPage = { cursor -> repository.myHandIns(cursor) },
    )

    /** 0 is Buscar, 1 is Mis reclamos, 2 is Entregados. */
    var tab by mutableIntStateOf(0)
        private set

    /** The object whose claim form is open, and its controller. Nothing here keeps the text. */
    var claiming by mutableStateOf<PublicItem?>(null)
        private set

    var claimForm by mutableStateOf<ClaimController?>(null)
        private set

    /** The claim whose delivery code is open, and its controller. The code lives only in the controller. */
    var delivering by mutableStateOf<MyClaim?>(null)
        private set

    var delivery by mutableStateOf<DeliveryController?>(null)
        private set

    fun openDelivery(claim: MyClaim) {
        delivery?.clear()
        delivering = claim
        delivery = DeliveryController(
            scope = viewModelScope,
            issue = { id -> repository.deliveryCode(id) },
            // Keeps counting while the phone sleeps; System.nanoTime would not.
            nanos = SystemClock::elapsedRealtimeNanos,
        ).also { it.request(claim.id) }
    }

    fun closeDelivery() {
        delivery?.clear()
        delivery = null
        delivering = null
        // Reception may have handed it over, or a 409 said the claim is no longer confirmed: read again.
        claims.start()
    }

    override fun onCleared() {
        delivery?.clear()
    }

    fun showSearch() {
        tab = 0
    }

    fun showClaims() {
        tab = 1
        // Reception can confirm while the app is open: every visit reads again, keeping what is shown.
        claims.start()
    }

    /** The hand-in form while it is open, and its controller. The code lives in the screen and nowhere else. */
    var handingIn by mutableStateOf<HandInController?>(null)
        private set

    fun openHandIn() {
        handingIn = HandInController(
            scope = viewModelScope,
            handIn = { request -> repository.handIn(request) },
            firstPage = { repository.myHandIns(null) },
            // Keeps counting while the phone sleeps; System.nanoTime would not.
            nanos = SystemClock::elapsedRealtimeNanos,
        )
    }

    /** Closes the form. What was handed in is read again either way; [seeHandedIn] goes to that tab. */
    fun closeHandIn(seeHandedIn: Boolean = false) {
        handingIn = null
        if (seeHandedIn) showHandedIn() else handedIn.start()
    }

    /** The spaces of a floor, as the map names them, or `null` when they could not be read. */
    suspend fun spaces(building: String, floor: String): List<FloorSpace>? =
        (repository.attempt { floorSpaces(building, floor) } as? LostFoundResult.Ok)?.value

    fun showHandedIn() {
        tab = 2
        // Reception hands objects over while the app is open: every visit reads again, keeping what is shown.
        handedIn.start()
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
            claims.start()
        }
    }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                val container = (this[APPLICATION_KEY] as KAppApplication).container
                LostFoundViewModel(
                    container.lostFound,
                    container.api.map::buildings,
                    floorSpaces = { building, floor -> container.floors.floor(building, floor).spaces },
                )
            }
        }
    }
}
