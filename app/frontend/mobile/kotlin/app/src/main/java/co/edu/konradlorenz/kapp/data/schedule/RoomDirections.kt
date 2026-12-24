package co.edu.konradlorenz.kapp.data.schedule

import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.data.map.FloorRepository
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable

/**
 * What the timetable says about one class, which is all "Cómo llegar" has to show when the map
 * cannot say where its room is. It travels between screens as plain text, so a class opens the
 * same directions from Inicio and from Horario: it is also the navigation route that opens them.
 */
@Serializable
data class ClassRef(
    val courseName: String,
    val startTime: String,
    val endTime: String,
    val sede: String,
    val buildingCode: String?,
    val room: String?,
    val professor: String,
    val group: String,
)

fun ClassOccurrence.ref() = ClassRef(courseName, startTime, endTime, sede, buildingCode, room, professor, group)

/**
 * A room a search found, as the navigation carries it: where to ask the map for it. Plain text,
 * like [ClassRef], because it is also the route. The internal [code] is only what the map is asked
 * with; [title] is what the card says when the room has neither a door number nor a name.
 */
@Serializable
data class SpaceRef(val buildingCode: String, val code: String)

/**
 * Everything the map knows about a room, written for a person: the building by name, never its
 * code, and the floor and wing as the building calls them.
 */
data class RoomPlace(
    /** Exactly as printed on the door. Absent when the door has no number: then there is no "Salón 405" to say. */
    val doorCode: String?,
    /** What the card is headed with when there is no [doorCode]: the space's name, else the room as the timetable writes it. */
    val title: String,
    val buildingName: String,
    /** The street address, when the map has it. */
    val address: String?,
    val floorCode: String,
    val floorName: String,
    /** The wing's name ("Ala norte"), only when the room is in a named wing. */
    val wing: String?,
    /** Code of the space on its floor's plan: what is selected when the room is drawn. */
    val spaceCode: String,
    val buildingCode: String,
)

/**
 * What "Cómo llegar" has to say about a room. The answers are about the room alone, so a search
 * result and a class open the same screen; only [NoRoom] and [NoBuilding] are a class's, because
 * only a class can lack a room or a building.
 */
sealed interface RoomDirections {

    data object Loading : RoomDirections

    /**
     * The room is drawn on its floor: the screen opens that floor with the room selected and
     * centred. [plan] is `null` when the floor could not be read; the card still says where it is.
     */
    data class Placed(val place: RoomPlace, val plan: FloorPlan?) : RoomDirections

    /**
     * The room is known - building, address, floor, wing - but nobody has drawn it yet. The card is
     * the answer; the floor is shown without anything highlighted, because nothing is known to
     * highlight.
     */
    data class Unplaced(val place: RoomPlace, val plan: FloorPlan?) : RoomDirections

    /** `404`: the map has no such room. For a class, the timetable is all there is. */
    data object NotOnMap : RoomDirections

    /** The timetable assigns no room to this class. */
    data object NoRoom : RoomDirections

    /** A room with no building: the map cannot be asked, because room numbers repeat across buildings. */
    data object NoBuilding : RoomDirections

    /** No network. */
    data object Offline : RoomDirections

    /** The map answered with an error. */
    data object Failed : RoomDirections
}

/**
 * Works out [RoomDirections] for a class with the answers the app already asks the map for: the
 * room (kept by [ScheduleRepository]), the buildings (for the address) and the floor. No endpoint
 * of its own, and no place named here: whatever the map does not answer, the screen does not say.
 */
class RoomDirectionsLoader(
    private val schedule: ScheduleRepository,
    private val map: MapApi,
    private val floors: FloorRepository,
) {

    private val lock = Mutex()
    private var addresses: Map<String, String?>? = null

    /** A class's room: only what the timetable names, so it may have no room or no building. */
    suspend fun load(ref: ClassRef): RoomDirections {
        val room = ref.room ?: return RoomDirections.NoRoom
        val building = ref.buildingCode ?: return RoomDirections.NoBuilding
        return load(room, building)
    }

    /**
     * The room [room] of [building]: what a class and a search result both open. [room] is the
     * space's `code` for the map, and also what a card with no door number or name is headed with.
     */
    suspend fun load(room: String, building: String): RoomDirections {
        return when (val lookup = schedule.space(room, building)) {
            RoomLookup.NotOnMap -> RoomDirections.NotOnMap
            RoomLookup.Offline -> RoomDirections.Offline
            RoomLookup.Failed -> RoomDirections.Failed
            is RoomLookup.Found -> {
                val space = lookup.space
                val place = RoomPlace(
                    doorCode = space.doorCode?.takeIf { it.isNotBlank() },
                    title = space.name?.takeIf { it.isNotBlank() } ?: room,
                    buildingName = space.building.name,
                    address = addressOf(space.building.code),
                    floorCode = space.floor.code,
                    floorName = space.floor.name,
                    wing = space.wing?.let { code -> space.building.wings.firstOrNull { it.code == code }?.name },
                    spaceCode = space.code,
                    buildingCode = space.building.code,
                )
                val plan = floor(place)
                if (space.placed) RoomDirections.Placed(place, plan) else RoomDirections.Unplaced(place, plan)
            }
        }
    }

    private suspend fun floor(place: RoomPlace): FloorPlan? = try {
        floors.floor(place.buildingCode, place.floorCode)
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        null
    }

    /** The address `GET /api/map/buildings` gives [code], read once; `null` when it has none or cannot be read. */
    private suspend fun addressOf(code: String): String? = lock.withLock {
        val known = addresses ?: try {
            map.buildings().associate { it.code to it.address?.takeIf(String::isNotBlank) }.also { addresses = it }
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            emptyMap()
        }
        known[code]
    }
}
