package co.edu.konradlorenz.kapp.ui.home

import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.DayFocus
import co.edu.konradlorenz.kapp.data.schedule.RoomLookup
import co.edu.konradlorenz.kapp.data.schedule.ScheduleRepository
import co.edu.konradlorenz.kapp.data.schedule.ScheduleResult
import co.edu.konradlorenz.kapp.data.schedule.WeekAgenda
import co.edu.konradlorenz.kapp.data.schedule.isRoomCode
import co.edu.konradlorenz.kapp.data.schedule.mapRoomName
import co.edu.konradlorenz.kapp.data.schedule.previousInOtherBuilding
import co.edu.konradlorenz.kapp.data.schedule.upcomingDay
import co.edu.konradlorenz.kapp.ui.schedule.roomKey
import java.time.LocalDate
import java.time.LocalTime
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * Inicio's day: what the timetable says about today and the next day with classes, kept up to date
 * with the clock.
 *
 * It is separate from [HomeViewModel] so the boundaries of what it knows are tested with the date
 * and time injected: the day changing under a running process, the card moving to the next class,
 * the week that cannot be read. [onChange] is told whenever [day] or [upcoming] change.
 */
internal class HomeDay(
    private val schedule: ScheduleRepository,
    private val today: () -> LocalDate,
    private val now: () -> LocalTime,
    private val scope: CoroutineScope,
    /** The map's walk in minutes from the class before to this one, or `null` when it cannot say. */
    private val walk: suspend (previous: ClassOccurrence, target: ClassOccurrence) -> Int? = { _, _ -> null },
    private val onChange: () -> Unit,
) {
    var day: DayState = DayState.Loading
        private set
    var upcoming: UpcomingState = UpcomingState.Unknown
        private set

    /** When the day on screen came from the offline copy, since when. */
    var offlineSince: Long? = null
        private set

    /** The day the classes were read for: when [today] is another one, they are yesterday's. */
    private var readFor: LocalDate? = null

    /** Today's classes as read, `null` until they are: the plan is drawn from these every minute. */
    private var classes: List<ClassOccurrence>? = null

    /** `sinuCode` to the pensum's name for the course, once the semáforo is read. */
    private var pensumNames: Map<String, String> = emptyMap()

    /** The map's building name, and for which class it was resolved. */
    private var building: Pair<ClassOccurrence, String>? = null

    /** The map's name for the rooms SINU wrote as a code, by [roomKey], and the rooms already asked. */
    private var roomNames: Map<String, String> = emptyMap()
    private val roomNamesAsked = mutableSetOf<String>()

    /** The walk to the class on the card, and for which class it was asked. */
    private var walkTo: Pair<ClassOccurrence, Int>? = null
    private var walkAsked: String? = null

    /** The class whose building was last asked of the map. */
    private var buildingAsked: String? = null

    private var loading: Job? = null

    /** The time on screen follows the clock: "En 40 minutos" is 39 a minute later. */
    fun startClock() {
        scope.launch {
            while (isActive) {
                val t = now()
                delay(60_000L - (t.second * 1000L + t.nano / 1_000_000L))
                refresh()
            }
        }
    }

    fun setPensumNames(names: Map<String, String>) {
        pensumNames = names
        render()
    }

    /**
     * Draws the day again at the time it is now, and reads it again if it is another day. Called
     * every minute and when the app comes back: a timer does not run while the phone sleeps.
     */
    fun refresh() {
        val read = readFor
        if (read != null && today() != read) load() else render()
    }

    /** Reads today's classes, and then the next day with classes. Cancels a read in flight. */
    fun load() {
        loading?.cancel()
        val date = today()
        readFor = date
        classes = null
        building = null
        buildingAsked = null
        roomNames = emptyMap()
        roomNamesAsked.clear()
        walkTo = null
        walkAsked = null
        offlineSince = null
        day = DayState.Loading
        upcoming = UpcomingState.Unknown
        onChange()
        loading = scope.launch { read(date) }
    }

    private suspend fun read(date: LocalDate) {
        val result = schedule.day(date)
        offlineSince = (result as? ScheduleResult.Ready)?.offlineSince
        when (result) {
            is ScheduleResult.Ready -> {
                classes = result.value
                render()
            }
            ScheduleResult.NoSchedule -> {
                day = DayState.NoSchedule
                onChange()
                return
            }
            ScheduleResult.Failed -> {
                day = DayState.Unavailable
                onChange()
                return
            }
        }
        readUpcoming(date)
    }

    private fun render() {
        val read = classes ?: return
        day = dayOf(read, now(), pensumNames, building, walkTo, roomNames)
        onChange()
        askBuilding()
        askWalk()
        askRoomNames()
    }

    /**
     * The building of the class on the card, from the map (#251): the card shows the sede until,
     * and unless, the room resolves. Asked again whenever the card moves to another class, and on
     * its own, so a slow map holds nothing back.
     */
    private fun askBuilding() {
        val focus = (day as? DayState.Classes)?.plan?.focus
        val occurrence = when (focus) {
            is DayFocus.Current -> focus.occurrence
            is DayFocus.Upcoming -> focus.occurrence
            else -> null
        } ?: return
        val key = occurrence.sectionCode + occurrence.startTime
        if (key == buildingAsked) return
        buildingAsked = key
        val date = readFor
        scope.launch {
            val name = schedule.buildingOf(occurrence) ?: return@launch
            if (readFor != date) return@launch
            building = occurrence to name
            render()
        }
    }

    /**
     * The map's name for each room of the day that SINU wrote as a code, once per room and on its own:
     * Inicio shows the name the map gives, and the code until it does (or when it never does).
     */
    private fun askRoomNames() {
        val read = classes ?: return
        val date = readFor
        read.forEach { occurrence ->
            val room = occurrence.room ?: return@forEach
            val building = occurrence.buildingCode ?: return@forEach
            // A door number is what the door says: the map has nothing to add to it.
            if (!isRoomCode(room)) return@forEach
            val key = roomKey(occurrence) ?: return@forEach
            if (!roomNamesAsked.add(key)) return@forEach
            scope.launch {
                when (val found = schedule.space(room, building)) {
                    is RoomLookup.Found -> {
                        val name = mapRoomName(room, found.space.name) ?: return@launch
                        if (readFor != date) return@launch
                        roomNames = roomNames + (key to name)
                        render()
                    }
                    // The map answered that it does not know the room: asking again would say the same.
                    RoomLookup.NotOnMap -> Unit
                    // No network or a failure: asked again at the next refresh. Nothing is drawn here, so no loop.
                    RoomLookup.Offline, RoomLookup.Failed -> roomNamesAsked.remove(key)
                }
            }
        }
    }

    /**
     * The walk from the class before to the one coming, when that is in another building (#301). Asked
     * once per class on the card, on its own like the building; whatever it cannot answer is left unsaid.
     */
    private fun askWalk() {
        val read = classes ?: return
        val target = ((day as? DayState.Classes)?.plan?.focus as? DayFocus.Upcoming)?.occurrence ?: return
        val key = target.sectionCode + target.startTime
        if (key == walkAsked) return
        walkAsked = key
        val previous = previousInOtherBuilding(read, target) ?: return
        val date = readFor
        scope.launch {
            val minutes = walk(previous, target) ?: return@launch
            if (readFor != date) return@launch
            walkTo = target to minutes
            render()
        }
    }

    /**
     * The next day with classes: this week's, and next week's only when this one has no later day.
     * A week that cannot be read says nothing, which is better than a day that may be wrong; a
     * week with no timetable (404) is known, and has no classes.
     */
    private suspend fun readUpcoming(date: LocalDate) {
        val thisWeek = when (val r = schedule.week(date)) {
            is ScheduleResult.Ready -> r.value
            ScheduleResult.NoSchedule -> return setUpcoming(UpcomingState.None)
            ScheduleResult.Failed -> return setUpcoming(UpcomingState.Unknown)
        }
        var nextWeek: WeekAgenda? = null
        var known = true
        if (upcomingDay(date, thisWeek, null) == null) {
            when (val r = schedule.week(date.plusDays(7))) {
                is ScheduleResult.Ready -> nextWeek = r.value
                ScheduleResult.NoSchedule -> Unit
                ScheduleResult.Failed -> known = false
            }
        }
        setUpcoming(upcomingStateOf(date, thisWeek, nextWeek, known))
    }

    private fun setUpcoming(state: UpcomingState) {
        upcoming = state
        onChange()
    }
}
