package co.edu.konradlorenz.kapp.data.schedule

import co.edu.konradlorenz.kapp.data.cache.OfflineCache
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import retrofit2.HttpException
import java.io.IOException
import java.time.LocalDate
import java.time.LocalTime
import java.util.concurrent.ConcurrentHashMap
import kotlin.coroutines.cancellation.CancellationException

/** What a read of the timetable ended in. */
sealed interface ScheduleResult<out T> {
    /** [offlineSince]: with no network, the copy OfflineCache saved then, not a fresh answer. */
    data class Ready<T>(val value: T, val offlineSince: Long? = null) : ScheduleResult<T>

    /** `404`: SINU has no timetable for this person this period. A state, not an error. */
    data object NoSchedule : ScheduleResult<Nothing>

    data object Failed : ScheduleResult<Nothing>
}

/** What the map answered for a class's room. */
sealed interface RoomLookup {
    data class Found(val space: SpaceDetail) : RoomLookup

    /** `404`: the building is mapped but this room is not on it yet, as `BI 301`. */
    data object NotOnMap : RoomLookup

    /** No network: asking again when there is one may well work. */
    data object Offline : RoomLookup

    /** A `5xx`, or anything else that kept the map from answering. */
    data object Failed : RoomLookup
}

/**
 * The timetable (docs/api/schedule.openapi.yaml): the whole schedule once - for `source` and the
 * person's period - and the resolved day and week views as they are asked for. Weeks are kept by
 * the date asked, so paging back and forth does not read them again.
 *
 * The server resolves which meetings happen on a date and which room is in force; nothing here
 * reimplements that, as the contract asks.
 */
class ScheduleRepository(
    private val api: ScheduleApi,
    private val map: MapApi,
    private val offline: OfflineCache? = null,
) {

    private val loading = Mutex()
    private val current = MutableStateFlow<ScheduleResult<Schedule>?>(null)
    private val weeks = mutableMapOf<String, WeekAgenda>()

    /** What the map answered per room, by building and number. Failures are not kept. */
    private val rooms = ConcurrentHashMap<String, RoomLookup>()

    /** The whole schedule, `null` until it is read. */
    val schedule: StateFlow<ScheduleResult<Schedule>?> = current.asStateFlow()

    suspend fun loadSchedule(): ScheduleResult<Schedule> = loading.withLock {
        current.value?.takeIf { it is ScheduleResult.Ready }?.let { return@withLock it }
        read { api.mySchedule() }.also { current.value = it }
    }

    /**
     * The classes of [date], Inicio's card. Kept in [offline] on every answer: with no network,
     * the copy is shown if it is of the same day - yesterday's classes would be wrong, not old.
     */
    suspend fun day(date: LocalDate): ScheduleResult<List<ClassOccurrence>> = try {
        val classes = api.myDay(date.toString())
        offline?.save(DAY_CACHE, SavedDay.serializer(), SavedDay(date.toString(), classes))
        ScheduleResult.Ready(classes)
    } catch (e: CancellationException) {
        throw e
    } catch (_: IOException) {
        offline?.read(DAY_CACHE, SavedDay.serializer())
            ?.takeIf { it.value.date == date.toString() }
            ?.let { ScheduleResult.Ready(it.value.classes, offlineSince = it.savedAt) }
            ?: ScheduleResult.Failed
    } catch (e: HttpException) {
        if (e.code() == 404) ScheduleResult.NoSchedule else ScheduleResult.Failed
    } catch (_: Exception) {
        ScheduleResult.Failed
    }

    suspend fun week(date: LocalDate): ScheduleResult<WeekAgenda> {
        weeks[date.toString()]?.let { return ScheduleResult.Ready(it) }
        return read { api.myWeek(date.toString()) }.also {
            if (it is ScheduleResult.Ready) weeks[date.toString()] = it.value
        }
    }

    /**
     * The room of a class, for its sheet and Inicio's card. A `404` is a room the map has not drawn
     * yet, not a failure. Each room is asked once: the answer, found or not on the map, is kept
     * until the session ends, and only a failure is asked again.
     */
    suspend fun space(room: String, buildingCode: String): RoomLookup {
        val key = "$buildingCode/$room"
        rooms[key]?.let { return it }
        val found = try {
            RoomLookup.Found(map.space(room, buildingCode))
        } catch (e: CancellationException) {
            throw e
        } catch (e: HttpException) {
            if (e.code() == 404) RoomLookup.NotOnMap else RoomLookup.Failed
        } catch (_: IOException) {
            RoomLookup.Offline
        } catch (_: Exception) {
            RoomLookup.Failed
        }
        if (found is RoomLookup.Found || found == RoomLookup.NotOnMap) rooms[key] = found
        return found
    }

    /**
     * The name of the building [occurrence]'s room is in, as the map writes it ("Edificio
     * Central"), or `null` when the room does not resolve: no room, no building, not on the map, or
     * no answer. Never the space's code: the plaques on the doors say 612, not EC-612 (#251).
     */
    suspend fun buildingOf(occurrence: ClassOccurrence): String? {
        val room = occurrence.room ?: return null
        val building = occurrence.buildingCode ?: return null
        return (space(room, building) as? RoomLookup.Found)?.space?.building?.name?.takeIf { it.isNotBlank() }
    }

    /** Forgets everything. Called when the session ends. */
    fun clear() {
        current.value = null
        weeks.clear()
        rooms.clear()
    }

    private suspend fun <T> read(call: suspend () -> T): ScheduleResult<T> = try {
        ScheduleResult.Ready(call())
    } catch (e: CancellationException) {
        throw e
    } catch (e: HttpException) {
        if (e.code() == 404) ScheduleResult.NoSchedule else ScheduleResult.Failed
    } catch (_: Exception) {
        ScheduleResult.Failed
    }
}

/** Inicio's day as OfflineCache keeps it: the classes, and which day they are of. */
@Serializable
private data class SavedDay(val date: String, val classes: List<ClassOccurrence>)

private const val DAY_CACHE = "day"

/** The seven keys of `WeekAgenda.days`, Monday first, as the contract runs its weeks. */
val WeekDays = listOf("MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY")

/** `"18:15"` as a time. The contract's `LocalTime` is always `HH:mm`. */
fun parseTime(time: String): LocalTime = LocalTime.parse(time)

/**
 * The classes of a day split the way Inicio draws them: the first one not over yet, and the ones
 * after it. `null` when every class of [classes] has ended by [now].
 */
fun nextClass(classes: List<ClassOccurrence>, now: LocalTime): Pair<ClassOccurrence, List<ClassOccurrence>>? {
    val index = classes.indexOfFirst { parseTime(it.endTime) > now }
    if (index < 0) return null
    return classes[index] to classes.drop(index + 1)
}

/** Minutes from [now] to [occurrence]'s start; `null` when it has already begun. */
fun minutesUntil(occurrence: ClassOccurrence, now: LocalTime): Int? {
    val start = parseTime(occurrence.startTime)
    if (start <= now) return null
    return ((start.toSecondOfDay() - now.toSecondOfDay()) / 60)
}
