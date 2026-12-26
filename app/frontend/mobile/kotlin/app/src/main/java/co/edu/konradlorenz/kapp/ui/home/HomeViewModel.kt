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
import co.edu.konradlorenz.kapp.data.schedule.DayFocus
import co.edu.konradlorenz.kapp.data.schedule.WeekAgenda
import co.edu.konradlorenz.kapp.data.schedule.LeaveAdvice
import co.edu.konradlorenz.kapp.data.schedule.dayPlan
import co.edu.konradlorenz.kapp.data.schedule.leaveAdvice
import co.edu.konradlorenz.kapp.data.schedule.previousInOtherBuilding
import co.edu.konradlorenz.kapp.data.schedule.walkMinutes
import co.edu.konradlorenz.kapp.data.schedule.upcomingDay
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepository
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreState
import co.edu.konradlorenz.kapp.data.session.SessionManager
import java.time.LocalDate
import java.time.LocalTime
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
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
    walk: suspend (ClassOccurrence, ClassOccurrence) -> Int? = { _, _ -> null },
    /** Tells the bottom bar which day was read, for its context capsule. */
    private val publishDay: (DayState, LocalDate) -> Unit = { _, _ -> },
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

    private val home: HomeDay = HomeDay(schedule, today, now, viewModelScope, walk) {
        uiState = uiState.copy(day = home.day, upcoming = home.upcoming)
        publishDay(home.day, today())
        offline("day", home.offlineSince)
    }

    /** Draws the day at the time it is now, and reads it again if the date changed (on resume). */
    fun refresh() = home.refresh()

    init {
        home.startClock()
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
                if (reads.day) home.load()
            }
        }
        viewModelScope.launch {
            semaphore.state.collect { state ->
                uiState = uiState.copy(semester = semesterOf(state))
                home.setPensumNames(pensumNamesOf(state))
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
    fun retryDay() = home.load()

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
                    { previous, target -> walkMinutes(container.directions, previous, target) },
                    { day, date -> container.barDay.value = co.edu.konradlorenz.kapp.ui.navigation.BarDay(date, day) },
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
    walk: Pair<ClassOccurrence, Int>? = null,
    roomNames: Map<String, String> = emptyMap(),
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
    // When to leave belongs to one class too, and only while it is the one coming: under way, it is late for it.
    val upcoming = (plan.focus as? DayFocus.Upcoming)?.occurrence
    val leave = upcoming?.let { next ->
        walk?.takeIf { (c, _) -> c.sectionCode == next.sectionCode && c.startTime == next.startTime }?.let { (_, minutes) ->
            val previous = previousInOtherBuilding(named, next) ?: return@let null
            // A walk longer than the gap is Horario's warning: on the card, with the class before already over, it would be stale.
            leaveAdvice(previous, next, minutes, now.hour * 60 + now.minute) as? LeaveAdvice.At
        }
    }
    return DayState.Classes(plan, name, leave, roomNames)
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
