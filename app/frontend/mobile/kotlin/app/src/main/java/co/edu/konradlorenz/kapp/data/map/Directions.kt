package co.edu.konradlorenz.kapp.data.map

import java.io.IOException
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.serialization.Serializable
import retrofit2.HttpException
import retrofit2.http.GET
import retrofit2.http.Query

/**
 * docs/api/map.openapi.yaml, `GET /api/map/directions` (map 3.10, ADR 0011): steps, never
 * sentences. The app writes them ([DirectionsText]) and says only what the map knows. Open to every
 * role, a visitor's included.
 */
interface DirectionsApi {

    @GET("api/map/directions")
    suspend fun directions(
        @Query("to") to: String,
        @Query("toBuilding") toBuilding: String,
        @Query("fromBuilding") fromBuilding: String? = null,
        @Query("from") from: String? = null,
        @Query("stepFree") stepFree: Boolean = false,
    ): DirectionsDto
}

/**
 * The answer as it arrives. Every enum is plain text here, so a value the contract adds later reaches
 * [toDirections] instead of failing the whole read: an unknown `kind` becomes [DirectionStep.Unknown],
 * and an unknown `precision` or `stepFree` becomes the least the map claims.
 */
@Serializable
data class DirectionsDto(
    val destination: DestinationDto,
    val precision: String,
    val walk: WalkDto? = null,
    val steps: List<StepDto> = emptyList(),
    val stepFree: String,
)

@Serializable
data class DestinationDto(
    val spaceCode: String,
    val doorCode: String? = null,
    val name: String,
    val buildingCode: String,
    val buildingName: String,
    val buildingAddress: String? = null,
    val floorCode: String? = null,
    val floorName: String? = null,
    val wing: String? = null,
)

@Serializable
data class WalkDto(val metres: Int, val minutes: Int)

@Serializable
data class StepDto(
    val kind: String,
    val buildingCode: String? = null,
    val address: String? = null,
    val floorName: String? = null,
    val entrances: List<EntranceDto> = emptyList(),
    val fromFloorName: String? = null,
    val toFloorName: String? = null,
    val options: List<VerticalOptionDto> = emptyList(),
    val floorCode: String? = null,
    val wing: String? = null,
)

@Serializable
data class EntranceDto(val spaceCode: String, val name: String)

@Serializable
data class VerticalOptionDto(val verticalCode: String, val typeCode: String, val name: String)

/** How exactly the map knows the room, from the most to the least. */
enum class Precision { Room, Wing, Floor, Building }

/** Whether the room can be reached without stairs. [Unknown] is what nobody has checked, and today it is every floor. */
enum class StepFree { Yes, No, Unknown }

/** The walk between two buildings: both numbers are estimates, from their footprints. */
data class Walk(val metres: Int, val minutes: Int)

/** The room asked for. Show [doorCode], or [name] without one: never [spaceCode]. */
data class Destination(
    val spaceCode: String,
    val doorCode: String?,
    val name: String,
    val buildingName: String,
    val address: String?,
    val floorName: String?,
    val wing: String?,
)

data class Entrance(val name: String)

/** One way between two floors, named by the map. [typeCode] only tells a lift from a stair; the name is the map's. */
data class VerticalOption(val typeCode: String, val name: String)

sealed interface DirectionStep {
    data class WalkToBuilding(val address: String?) : DirectionStep
    data class Enter(val floorName: String?, val entrances: List<Entrance>) : DirectionStep
    data class TakeVertical(val fromFloorName: String?, val toFloorName: String?, val options: List<VerticalOption>) : DirectionStep
    data class FindSpace(val floorName: String?, val wing: String?) : DirectionStep

    /** A `kind` this version of the app does not know: shown as such, never dropped silently, never guessed. */
    data class Unknown(val kind: String) : DirectionStep
}

data class Directions(
    val destination: Destination,
    val precision: Precision,
    val walk: Walk?,
    val steps: List<DirectionStep>,
    val stepFree: StepFree,
)

private fun parsePrecision(value: String) = when (value) {
    "ROOM" -> Precision.Room
    "WING" -> Precision.Wing
    "FLOOR" -> Precision.Floor
    else -> Precision.Building
}

private fun parseStepFree(value: String) = when (value) {
    "YES" -> StepFree.Yes
    "NO" -> StepFree.No
    else -> StepFree.Unknown
}

fun DirectionsDto.toDirections(): Directions {
    val room = destination
    return Directions(
        destination = Destination(
            spaceCode = room.spaceCode,
            doorCode = room.doorCode?.takeIf { it.isNotBlank() },
            name = room.name,
            buildingName = room.buildingName,
            address = room.buildingAddress?.takeIf { it.isNotBlank() },
            floorName = room.floorName,
            wing = room.wing?.takeIf { it.isNotBlank() },
        ),
        precision = parsePrecision(precision),
        walk = walk?.let { Walk(it.metres, it.minutes) },
        steps = steps.map { it.toStep(room.floorName) },
        stepFree = parseStepFree(stepFree),
    )
}

private fun StepDto.toStep(destinationFloor: String?): DirectionStep = when (kind) {
    "WALK_TO_BUILDING" -> DirectionStep.WalkToBuilding(address?.takeIf { it.isNotBlank() })
    "ENTER" -> DirectionStep.Enter(floorName, entrances.map { Entrance(it.name) })
    "TAKE_VERTICAL" -> DirectionStep.TakeVertical(
        fromFloorName,
        toFloorName,
        options.map { VerticalOption(it.typeCode, it.name) },
    )
    "FIND_SPACE" -> DirectionStep.FindSpace(destinationFloor.takeIf { floorCode != null }, wing)
    else -> DirectionStep.Unknown(kind)
}

/** How a read of the directions ended. Each is its own answer: the screen never says "nothing" for "could not ask". */
sealed interface DirectionsOutcome {
    data class Found(val directions: Directions) : DirectionsOutcome

    /** `404`: the map has no such space or building. */
    data object NotOnMap : DirectionsOutcome

    data object Offline : DirectionsOutcome

    data object Failed : DirectionsOutcome
}

class DirectionsLoader(private val api: DirectionsApi) {

    suspend fun load(room: String, building: String, fromBuilding: String? = null, from: String? = null, stepFree: Boolean = false): DirectionsOutcome =
        try {
            DirectionsOutcome.Found(api.directions(room, building, fromBuilding, from, stepFree).toDirections())
        } catch (e: CancellationException) {
            throw e
        } catch (e: HttpException) {
            if (e.code() == 404) DirectionsOutcome.NotOnMap else DirectionsOutcome.Failed
        } catch (_: IOException) {
            DirectionsOutcome.Offline
        } catch (_: Exception) {
            DirectionsOutcome.Failed
        }
}
