package co.edu.konradlorenz.kapp.ui.schedule

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import co.edu.konradlorenz.kapp.KAppApplication
import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.RoomLookup
import co.edu.konradlorenz.kapp.data.schedule.Schedule
import co.edu.konradlorenz.kapp.data.schedule.ScheduleViewKey
import co.edu.konradlorenz.kapp.data.schedule.ScheduleViewStore
import co.edu.konradlorenz.kapp.data.schedule.swipeTarget
import co.edu.konradlorenz.kapp.data.schedule.ScheduleRepository
import co.edu.konradlorenz.kapp.data.schedule.ScheduleResult
import co.edu.konradlorenz.kapp.data.schedule.SpaceDetail
import co.edu.konradlorenz.kapp.data.schedule.WeekAgenda
import co.edu.konradlorenz.kapp.data.schedule.dayAfterClock
import co.edu.konradlorenz.kapp.data.schedule.isOnToday
import co.edu.konradlorenz.kapp.data.schedule.previousInOtherBuilding
import co.edu.konradlorenz.kapp.data.schedule.walkKey
import co.edu.konradlorenz.kapp.data.schedule.walkMinutes
import co.edu.konradlorenz.kapp.data.schedule.weekStartOf
import java.time.LocalDate
import java.time.LocalTime
import java.time.YearMonth
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** The three views issue #45 asks for, all drawn from one `GET /api/schedule/me/week`. */
enum class ScheduleView { Day, TwoDays, Week, Month }

/** The room of the class whose sheet is open. */
sealed interface RoomState {
    /** `room` is `null`: no classroom assigned for this stretch. Nothing to look up. */
    data object NoRoom : RoomState

    /** `buildingCode` is `null`: the sede is not mapped to a building yet. The room, no map. */
    data object NotMapped : RoomState

    data object Loading : RoomState
    data class Ready(val space: SpaceDetail) : RoomState

    /** The building is on the map, this room is not yet (`404`). Said as such, not as a failure. */
    data object NotOnMap : RoomState

    /** The map could not be asked: no network, or the server failed. */
    data object Failed : RoomState
}

/**
 * Horario (issue #45): the week, read-only, as a day, two days or the whole week; and the room of a
 * class, from the map. There is no control anywhere to build a timetable or add or drop a course:
 * that is SINU's, and the contract has no route for it.
 */
class ScheduleViewModel(
    private val repository: ScheduleRepository,
    private val todayOf: () -> LocalDate = LocalDate::now,
    private val nowOf: () -> LocalTime = LocalTime::now,
    private val viewStore: ScheduleViewStore? = null,
    /** The map's walk in minutes between two classes' buildings, or `null` when it cannot say. */
    private val walk: suspend (ClassOccurrence, ClassOccurrence) -> Int? = { _, _ -> null },
) : ViewModel() {

    /** The whole schedule: what says whether the data is `TEST`. */
    val schedule: StateFlow<ScheduleResult<Schedule>?> = repository.schedule

    /** Any date inside the week shown; the server snaps it to that week's Monday. */
    var anchor by mutableStateOf(todayOf())
        private set

    var week by mutableStateOf<ScheduleResult<WeekAgenda>?>(null)
        private set

    var view by mutableStateOf(viewStore?.view?.let { ScheduleView.valueOf(it.name) } ?: ScheduleView.Day)
        private set

    /** The day Horario marks as today, read again by [refresh]: the process may outlive the day. */
    var today by mutableStateOf(todayOf())
        private set

    /** The minute of the day the line of "ahora" is drawn at, also read again by [refresh]. */
    var nowMinute by mutableStateOf(minuteNow())
        private set

    /** The minute of the day if [date] is today, else null: only today has classes that already started. */
    fun nowIfToday(date: LocalDate): Int? = if (date == today) nowMinute else null

    /** 0 is Monday. Starts on today. */
    var selectedDay by mutableStateOf(today.dayOfWeek.value - 1)
        private set

    /** The month the Mes view shows, which starts on today's. */
    var month by mutableStateOf(YearMonth.from(today))
        private set

    /** The day open, as a date: the selected weekday of the week [anchor] is in. */
    val selectedDate: LocalDate get() = weekStartOf(anchor).plusDays(selectedDay.toLong())

    /** Whether Hoy has nothing to do. It is shown only when it has. */
    val onToday: Boolean get() = isOnToday(view == ScheduleView.Month, selectedDate, month, today)

    /** The building the map names for a room, by `buildingCode/room`. A room it cannot place is absent. */
    var buildings by mutableStateOf<Map<String, String>>(emptyMap())
        private set

    /**
     * The name the map gives a room whose SINU value is a code (`P2-SALA-COMPUTO-1`), by [roomKey]. A plain
     * number ("405") is what the door says and stays as it is; a room the map does not name has no entry.
     */
    var roomNames by mutableStateOf<Map<String, String>>(emptyMap())
        private set

    private val buildingsAsked = mutableSetOf<String>()

    /** The walk the map gave between two buildings, by [walkKey]. A walk it did not give is absent. */
    var walks by mutableStateOf<Map<String, Int>>(emptyMap())
        private set

    private val walksAsked = mutableSetOf<String>()

    var openClass by mutableStateOf<ClassOccurrence?>(null)
        private set

    var room by mutableStateOf<RoomState>(RoomState.NoRoom)
        private set

    private var roomJob: Job? = null

    init {
        viewModelScope.launch { repository.loadSchedule() }
        loadWeek()
    }

    fun retry() {
        buildingsAsked.clear()
        walksAsked.clear()
        viewModelScope.launch { repository.loadSchedule() }
        loadWeek()
    }

    private fun minuteNow() = nowOf().let { it.hour * 60 + it.minute }

    /**
     * Reads the clock again: the line of "ahora" moves, and if the date changed while the app was
     * open, so does today. Called every minute and when the app comes back, as Inicio does, since a
     * timer does not run while the phone sleeps.
     */
    fun refresh() {
        nowMinute = minuteNow()
        val wasToday = today
        val isToday = todayOf()
        if (isToday == wasToday) return
        today = isToday
        val open = dayAfterClock(selectedDate, wasToday, isToday)
        if (open != selectedDate) goTo(open)
        if (view == ScheduleView.Month && month == YearMonth.from(wasToday)) month = YearMonth.from(isToday)
    }

    /** Hoy: back to today in one tap, whatever is open. */
    fun goToToday() {
        refresh()
        goTo(today)
    }

    /** Any day, keeping the view that is open, and reading its week when it is another one. */
    private fun goTo(date: LocalDate) {
        selectedDay = date.dayOfWeek.value - 1
        month = YearMonth.from(date)
        if (weekStartOf(date) != weekStartOf(anchor)) {
            anchor = date
            loadWeek()
        } else {
            anchor = date
        }
    }

    /**
     * Asks the map for the building of each of [classes] once, for the rows: the building says where
     * to walk, the sede does not (#293). What the map cannot place gets no building and no sede.
     */
    fun resolveBuildings(classes: List<ClassOccurrence>) {
        classes.forEach { occurrence ->
            val key = roomKey(occurrence) ?: return@forEach
            if (!buildingsAsked.add(key)) return@forEach
            val room = occurrence.room ?: return@forEach
            val code = occurrence.buildingCode ?: return@forEach
            viewModelScope.launch {
                when (val found = repository.space(room, code)) {
                    is RoomLookup.Found -> {
                        found.space.building.name.takeIf { it.isNotBlank() }?.let { buildings = buildings + (key to it) }
                        mapRoomName(room, found.space.name)?.let { roomNames = roomNames + (key to it) }
                    }
                    // The map answered that it does not know the room: asking again would say the same.
                    RoomLookup.NotOnMap -> Unit
                    // No network, or the map failed: the next time the day is drawn it is asked again.
                    RoomLookup.Offline, RoomLookup.Failed -> buildingsAsked.remove(key)
                }
            }
        }
    }

    /**
     * Asks the map once for the walk to each class that comes after one in another building, in each of
     * [days]: Horario warns when the gap between them is shorter. What it cannot answer is asked again
     * the next time the day is drawn; a building with no footprint has no walk and stays unsaid.
     */
    fun resolveWalks(days: List<List<ClassOccurrence>>) {
        days.forEach { classes ->
            classes.forEach { target ->
                val previous = previousInOtherBuilding(classes, target) ?: return@forEach
                val key = walkKey(previous, target) ?: return@forEach
                if (!walksAsked.add(key)) return@forEach
                viewModelScope.launch {
                    val minutes = walk(previous, target)
                    if (minutes == null) walksAsked.remove(key) else walks = walks + (key to minutes)
                }
            }
        }
    }

    fun show(view: ScheduleView) {
        this.view = view
        viewStore?.view = ScheduleViewKey.valueOf(view.name)
    }

    /** A swipe in Día or 2 días, or its action for TalkBack: [step] days, across the week's edge. */
    fun swipe(step: Int) {
        if (view != ScheduleView.Day && view != ScheduleView.TwoDays) return
        goTo(swipeTarget(view == ScheduleView.TwoDays, selectedDate, step))
    }

    fun select(day: Int) {
        selectedDay = day.coerceIn(0, 6)
    }

    fun previousMonth() {
        month = month.minusMonths(1)
    }

    fun nextMonth() {
        month = month.plusMonths(1)
    }

    /** A day tapped in the Mes view: Día, on that day's week. */
    fun openDay(date: LocalDate) {
        view = ScheduleView.Day
        goTo(date)
    }

    fun previousWeek() {
        anchor = anchor.minusWeeks(1)
        loadWeek()
    }

    fun nextWeek() {
        anchor = anchor.plusWeeks(1)
        loadWeek()
    }

    /**
     * Opens a class's sheet and, when it has both a room and a mapped building, asks the map for
     * that room - always with `buildingCode`, since room numbers repeat across buildings.
     */
    fun open(occurrence: ClassOccurrence) {
        openClass = occurrence
        roomJob?.cancel()
        val number = occurrence.room
        val building = occurrence.buildingCode
        room = when {
            number == null -> RoomState.NoRoom
            building == null -> RoomState.NotMapped
            else -> RoomState.Loading
        }
        if (number != null && building != null) {
            roomJob = viewModelScope.launch {
                room = when (val found = repository.space(number, building)) {
                    is RoomLookup.Found -> RoomState.Ready(found.space)
                    RoomLookup.NotOnMap -> RoomState.NotOnMap
                    RoomLookup.Offline, RoomLookup.Failed -> RoomState.Failed
                }
            }
        }
    }

    fun close() {
        openClass = null
        roomJob?.cancel()
    }

    private fun loadWeek() {
        week = null
        val asked = anchor
        viewModelScope.launch {
            val result = repository.week(asked)
            if (asked == anchor) week = result
        }
    }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                val container = (this[APPLICATION_KEY] as KAppApplication).container
                ScheduleViewModel(
                    container.schedule,
                    container.today,
                    container.now,
                    container.scheduleView,
                    { previous, target -> walkMinutes(container.directions, previous, target) },
                )
            }
        }
    }
}

/** What identifies a class's room across buildings, since room numbers repeat; `null` with no room or building. */
fun roomKey(occurrence: ClassOccurrence): String? {
    val room = occurrence.room ?: return null
    val building = occurrence.buildingCode ?: return null
    return "$building/$room"
}

/** The map's name for a room, only when SINU gave a code (it has a hyphen, like `P2-SALA-COMPUTO-1`) and the map has a name. */
fun mapRoomName(room: String, mapName: String?): String? =
    mapName?.trim()?.takeIf { it.isNotEmpty() && '-' in room && !it.equals(room, ignoreCase = true) }
