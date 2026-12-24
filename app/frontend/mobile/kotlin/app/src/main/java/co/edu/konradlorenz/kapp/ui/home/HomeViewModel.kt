package co.edu.konradlorenz.kapp.ui.home

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.asImageBitmap
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import co.edu.konradlorenz.kapp.KAppApplication
import co.edu.konradlorenz.kapp.data.profile.LocalAvatar
import co.edu.konradlorenz.kapp.data.profile.ProfileRepository
import co.edu.konradlorenz.kapp.data.profile.ProfileState
import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.ScheduleRepository
import co.edu.konradlorenz.kapp.data.schedule.ScheduleResult
import co.edu.konradlorenz.kapp.data.schedule.DayFocus
import co.edu.konradlorenz.kapp.data.schedule.WeekAgenda
import co.edu.konradlorenz.kapp.data.schedule.dayPlan
import co.edu.konradlorenz.kapp.data.schedule.upcomingDay
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepository
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreState
import co.edu.konradlorenz.kapp.data.session.SessionManager
import java.time.LocalDate
import java.time.LocalTime
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext

/**
 * Holds what Inicio has on it: the greeting from [profile], the day from [schedule] - for a student
 * or a professor - and a student's semester card from [semaphore].
 *
 * The three arrive separately, as the mockups ask: a student with no timetable still has a
 * semáforo, and none of them waits for another.
 */
class HomeViewModel(
    profile: ProfileRepository,
    session: SessionManager,
    semaphore: SemaphoreRepository,
    private val schedule: ScheduleRepository,
    private val today: () -> LocalDate = LocalDate::now,
    private val now: () -> LocalTime = LocalTime::now,
    private val localAvatar: LocalAvatar? = null,
) : ViewModel() {

    var uiState by mutableStateOf(
        SampleHomeUiState.copy(student = null, day = DayState.Loading, semester = SemesterState.Loading),
    )
        private set

    /** Which of the three cards are showing an offline copy, and since when. */
    private val offlineSince = mutableMapOf<String, Long>()

    private fun offline(card: String, since: Long?) {
        if (since == null) offlineSince.remove(card) else offlineSince[card] = since
        uiState = uiState.copy(offlineSince = offlineSince.values.minOrNull())
    }

    /** Today's classes as read, `null` until they are: the plan is drawn from these every minute. */
    private var dayClasses: List<ClassOccurrence>? = null

    /** `sinuCode` to the pensum's name for the course, once the semáforo is read. */
    private var pensumNames: Map<String, String> = emptyMap()

    /** The map's building name, and for which class it was resolved. */
    private var resolvedBuilding: Pair<ClassOccurrence, String>? = null

    /** Draws the day again from what was read, at the time it is now. */
    private fun render() {
        val classes = dayClasses ?: return
        uiState = uiState.copy(day = dayOf(classes, now(), pensumNames, resolvedBuilding))
    }

    init {
        viewModelScope.launch {
            // The time on screen follows the clock: "En 40 minutos" is 39 a minute later.
            while (isActive) {
                val t = now()
                delay(60_000L - (t.second * 1000L + t.nano / 1_000_000L))
                render()
            }
        }
        viewModelScope.launch {
            profile.state.collect { state ->
                // A profile that failed to load leaves the greeting without a name rather than
                // with somebody else's. Perfil is where it can be tried again.
                uiState = uiState.copy(student = (state as? ProfileState.Ready)?.profile?.toStudent())
                offline("profile", (state as? ProfileState.Ready)?.offlineSince)
            }
        }
        viewModelScope.launch {
            // Each card is read only for a role that has it: the others answer 403, and Inicio
            // does not draw the card for them. The role can arrive after this screen does.
            session.session.map { it?.profileRole }.distinctUntilChanged().collect { role ->
                val reads = homeReadsFor(role)
                if (reads.semester) launch { semaphore.load() }
                if (reads.day) launch { loadDay() }
            }
        }
        viewModelScope.launch {
            semaphore.state.collect { state ->
                uiState = uiState.copy(semester = semesterOf(state))
                pensumNames = pensumNamesOf(state)
                render()
                offline("semester", (state as? SemaphoreState.Ready)?.offlineSince)
            }
        }
        localAvatar?.let { avatar ->
            viewModelScope.launch {
                // The signed-in person's own photo, read again when they change it in Perfil.
                val userId = profile.state.map { (it as? ProfileState.Ready)?.profile?.id }.distinctUntilChanged()
                combine(userId, avatar.changes) { id, _ -> id }.collect { id ->
                    val photo = id?.let { withContext(Dispatchers.IO) { avatar.photo(it) }?.asImageBitmap() }
                    uiState = uiState.copy(photo = photo)
                }
            }
        }
    }

    /** Asks for the day again after it could not be read. The card shows the skeleton meanwhile. */
    fun retryDay() {
        dayClasses = null
        uiState = uiState.copy(day = DayState.Loading, upcoming = UpcomingState.Unknown)
        viewModelScope.launch { loadDay() }
    }

    private suspend fun loadDay() {
        // Read first, then copy: copying the state around the call would write back whatever it
        // held when the call began, undoing a greeting that arrived in the meantime.
        val date = today()
        val result = schedule.day(date)
        offline("day", (result as? ScheduleResult.Ready)?.offlineSince)
        resolvedBuilding = null
        when (result) {
            is ScheduleResult.Ready -> {
                dayClasses = result.value
                render()
            }
            ScheduleResult.NoSchedule -> {
                dayClasses = null
                uiState = uiState.copy(day = DayState.NoSchedule)
                return
            }
            ScheduleResult.Failed -> {
                dayClasses = null
                uiState = uiState.copy(day = DayState.Unavailable)
                return
            }
        }

        // The building, from the map (#251): the card shows the sede until, and unless, the room
        // resolves. The map's answer is kept per room, so this asks once a session.
        val focus = (uiState.day as? DayState.Classes)?.plan?.focus
        val occurrence = when (focus) {
            is DayFocus.Current -> focus.occurrence
            is DayFocus.Upcoming -> focus.occurrence
            else -> null
        }
        if (occurrence != null) {
            schedule.buildingOf(occurrence)?.let {
                resolvedBuilding = occurrence to it
                render()
            }
        }

        loadUpcoming(date)
    }

    /**
     * The next day with classes: this week's, and next week's only when this one has no later day.
     * When a week cannot be read nothing is said, which is better than a day that may be wrong.
     */
    private suspend fun loadUpcoming(date: LocalDate) {
        val thisWeek = (schedule.week(date) as? ScheduleResult.Ready)?.value
        if (thisWeek == null) {
            uiState = uiState.copy(upcoming = UpcomingState.Unknown)
            return
        }
        var nextWeek: WeekAgenda? = null
        var known = true
        if (upcomingDay(date, thisWeek, null) == null) {
            nextWeek = (schedule.week(date.plusDays(7)) as? ScheduleResult.Ready)?.value
            known = nextWeek != null
        }
        uiState = uiState.copy(upcoming = upcomingStateOf(date, thisWeek, nextWeek, known))
    }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                val container = (this[APPLICATION_KEY] as KAppApplication).container
                HomeViewModel(
                    container.profile,
                    container.session,
                    container.semaphore,
                    container.schedule,
                    container.today,
                    container.now,
                    container.localAvatar,
                )
            }
        }
    }
}

/**
 * Inicio's headline out of the classes read for today: the card for what is next or under way, and
 * the whole day under "Tu día". [names] are the pensum's names by SINU code: a class takes the
 * pensum's name when the code matches and keeps exactly what SINU sent otherwise. Names are never
 * re-cased here, which would break "TIC".
 *
 * An empty list is a read that succeeded and found nothing; a timetable that was not read never
 * reaches this function.
 */
internal fun dayOf(
    classes: List<ClassOccurrence>,
    now: LocalTime,
    names: Map<String, String> = emptyMap(),
    building: Pair<ClassOccurrence, String>? = null,
): DayState {
    if (classes.isEmpty()) return DayState.NoClassesToday
    val named = classes.map { c -> names[c.sinuCode]?.let { c.copy(courseName = it) } ?: c }
    val plan = dayPlan(named, now)
    val focus = when (val f = plan.focus) {
        is DayFocus.Current -> f.occurrence
        is DayFocus.Upcoming -> f.occurrence
        else -> null
    }
    // The building belongs to one class: it is shown only while that class is the one on the card.
    val name = building?.takeIf { (c, _) -> focus != null && c.sectionCode == focus.sectionCode && c.startTime == focus.startTime }?.second
    return DayState.Classes(plan, name)
}

/** The pensum's course names by SINU code, from the non-elective slots; empty until it is read. */
internal fun pensumNamesOf(state: SemaphoreState): Map<String, String> =
    (state as? SemaphoreState.Ready)?.data?.pensum?.courses.orEmpty()
        .filter { !it.isElectiveSlot && it.sinuCode != null }
        .associate { it.sinuCode!! to it.name }

/**
 * "Mañana" and the like out of this week and next. [known] is false when next week was needed and
 * could not be read: then there is nothing to say, as opposed to there being no class.
 */
internal fun upcomingStateOf(date: LocalDate, thisWeek: WeekAgenda, nextWeek: WeekAgenda?, known: Boolean): UpcomingState {
    val day = upcomingDay(date, thisWeek, nextWeek)
    return when {
        day != null -> UpcomingState.Day(
            day.date,
            day.classes.minOf { it.startTime },
            day.classes.size,
            tomorrow = day.date == date.plusDays(1),
        )
        known -> UpcomingState.None
        else -> UpcomingState.Unknown
    }
}

/** The semester card out of the semáforo: the summary's credits, and the courses being taken. */
internal fun semesterOf(state: SemaphoreState): SemesterState = when (state) {
    SemaphoreState.Loading -> SemesterState.Loading
    SemaphoreState.Failed, SemaphoreState.NoProgram -> SemesterState.Unavailable
    is SemaphoreState.Ready -> state.data.summary.let { summary ->
        SemesterState.Ready(
            level = summary.currentLevel,
            coursesInProgress = state.data.semaphore.courses.count { it.status == "IN_PROGRESS" },
            creditsPassed = summary.creditsPassed,
            creditsInProgress = summary.creditsInProgress,
            creditsRemaining = summary.creditsRemaining,
            totalCredits = summary.totalCredits,
            percentComplete = summary.percentComplete,
        )
    }
}
