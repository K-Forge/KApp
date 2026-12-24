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
import co.edu.konradlorenz.kapp.data.schedule.minutesUntil
import co.edu.konradlorenz.kapp.data.schedule.nextClass
import co.edu.konradlorenz.kapp.data.schedule.ref
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepository
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreState
import co.edu.konradlorenz.kapp.data.session.SessionManager
import co.edu.konradlorenz.kapp.ui.common.hexColor
import co.edu.konradlorenz.kapp.ui.theme.Subject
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

    init {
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
        uiState = uiState.copy(day = DayState.Loading)
        viewModelScope.launch { loadDay() }
    }

    private suspend fun loadDay() {
        // Read first, then copy: copying the state around the call would write back whatever it
        // held when the call began, undoing a greeting that arrived in the meantime.
        val result = schedule.day(today())
        uiState = uiState.copy(day = dayOf(result, now()))
        offline("day", (result as? ScheduleResult.Ready)?.offlineSince)

        // Then the building, from the map (#251): the card shows the sede until, and unless, the
        // room resolves. The map's answer is kept per room, so this asks once a session.
        val next = (result as? ScheduleResult.Ready)?.let { nextClass(it.value, now()) }?.first ?: return
        val building = schedule.buildingOf(next) ?: return
        uiState = uiState.copy(day = uiState.day.withBuilding(next, building))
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
 * Inicio's headline card out of `GET /api/schedule/me/day`: the first class not over yet on the
 * card, the rest under "Resto del dia". A `404` is a person with no timetable this period, which
 * the mockup draws as a task, not an error.
 */
internal fun dayOf(result: ScheduleResult<List<ClassOccurrence>>, now: LocalTime): DayState = when (result) {
    ScheduleResult.NoSchedule -> DayState.NoSchedule
    ScheduleResult.Failed -> DayState.Unavailable
    is ScheduleResult.Ready -> when {
        result.value.isEmpty() -> DayState.NoClassesToday
        else -> nextClass(result.value, now)?.let { (next, later) ->
            DayState.Classes(
                next = NextClass(
                    courseName = next.courseName,
                    startTime = next.startTime,
                    endTime = next.endTime,
                    room = next.room,
                    building = next.sede,
                    color = hexColor(next.color, Subject),
                    // The badge is for the class about to start. "Empieza en 154 min" is a sum to
                    // do, and the start time is printed right under it anyway.
                    startsInMinutes = minutesUntil(next, now)?.takeIf { it <= 60 },
                    ref = next.ref(),
                ),
                later = later.map {
                    UpcomingClass(
                        courseName = it.courseName,
                        startTime = it.startTime,
                        endTime = it.endTime,
                        room = it.room,
                        building = it.sede,
                        color = hexColor(it.color, Subject),
                    )
                },
            )
        } ?: DayState.DoneForToday
    }
}

/**
 * [day] with [building] in place of the sede on the next class's card, if that card is still
 * [occurrence]'s. The day may have been read again while the map was being asked.
 */
internal fun DayState.withBuilding(occurrence: ClassOccurrence, building: String): DayState = when {
    this !is DayState.Classes -> this
    next.courseName != occurrence.courseName || next.startTime != occurrence.startTime -> this
    else -> copy(next = next.copy(building = building))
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
