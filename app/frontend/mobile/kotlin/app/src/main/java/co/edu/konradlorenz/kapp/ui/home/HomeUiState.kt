package co.edu.konradlorenz.kapp.ui.home

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import co.edu.konradlorenz.kapp.data.network.UserProfile
import co.edu.konradlorenz.kapp.data.schedule.DayPlan
import co.edu.konradlorenz.kapp.data.schedule.LeaveAdvice
import co.edu.konradlorenz.kapp.data.session.ProfileRole
import co.edu.konradlorenz.kapp.ui.navigation.KAppDestination
import java.time.LocalDate

/**
 * What Inicio has on it.
 *
 * The screen is fed by two services that answer independently, so it is modelled as two states
 * rather than one: docs/design/mobile/EstadosHome.dc.html draws a day that is still loading, or
 * empty, or missing entirely, next to a semester card that is none of those. Folding them together
 * would force the whole screen to wait for the slower of the two, which is the one thing the
 * mockups say not to do.
 *
 * Who is being greeted comes from the profile (ProfileRepository), which is read once per session
 * and usually here before Inicio is: [student] is `null` only in the moment it is not.
 */
data class HomeUiState(
    val student: Student?,
    val day: DayState,
    /** The next day with classes after today; only asked once today's classes are on screen. */
    val upcoming: UpcomingState = UpcomingState.Unknown,
    val semester: SemesterState,
    /** The photo picked in Perfil on this phone (LocalAvatar), drawn instead of the initials. */
    val photo: ImageBitmap? = null,
    /**
     * When the oldest of the copies on screen was saved, if any of them came from OfflineCache
     * because there was no network (#232). `null` when everything is fresh.
     */
    val offlineSince: Long? = null,
)

/**
 * Who is being greeted.
 *
 * [firstName] goes in the greeting and [initials] in the avatar, which is what the mockup draws in
 * place of a photo. [programme] is `academic.programName`, which only a student has.
 */
data class Student(val firstName: String, val initials: String, val programme: String? = null)

/**
 * Builds the greeting and the avatar out of a full name.
 *
 * Two initials at most: "Pepe Pérez Gómez" is PP, not PPG, because the avatar is a 34 dp circle.
 * A single-word name gives a single letter rather than a doubled one.
 */
fun student(fullName: String): Student {
    val words = fullName.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
    val firstName = words.firstOrNull().orEmpty()
    val initials = words.take(2).map { it.first().uppercaseChar() }.joinToString("")
    return Student(firstName = firstName, initials = initials)
}

/**
 * The greeting out of a profile. Microsoft's given name can be two words - "Laura Marcela" - and
 * the greeting takes the first; the initials are the first name's and the first surname's, which
 * is what the person would write.
 */
fun UserProfile.toStudent(): Student {
    val first = firstName.trim().split(Regex("\\s+")).firstOrNull().orEmpty()
    val initials = listOf(firstName, lastName)
        .mapNotNull { it.trim().firstOrNull()?.uppercaseChar() }
        .joinToString("")
    return Student(firstName = first, initials = initials, programme = academic?.programName)
}

/**
 * The student's classes today, as `GET /api/schedule/me/day` answers.
 *
 * Loading, a 404, an empty list, a failure and a list. Only a read that succeeded and came back
 * empty says there are no classes: a timetable that has not been read, or could not be, never does.
 */
sealed interface DayState {

    /** Waiting on schedule-service. */
    data object Loading : DayState

    /**
     * `day` answered 404: this student has never built a schedule.
     *
     * A task, not an error, which is why the mockup gives it a button and not a warning.
     */
    data object NoSchedule : DayState

    /** `day` answered `[]`: there is a schedule, and nothing on it today. */
    data object NoClassesToday : DayState

    /** It could not be read. One line, rather than a skeleton that never resolves. */
    data object Unavailable : DayState

    /**
     * `day` answered with classes. [plan] is the whole day: what is next or under way, what is
     * over and the gaps between (also when every class is over, so "Tu día" still shows them).
     * [building] is the building's name for the focus class once the map resolves its room
     * (#251); until then, or when it does not, the card shows the sede.
     */
    data class Classes(
        val plan: DayPlan,
        val building: String? = null,
        val leave: LeaveAdvice.At? = null,
        /** The map's name for a room SINU wrote as a code, by [roomKey]; a room the map does not name has none. */
        val roomNames: Map<String, String> = emptyMap(),
    ) : DayState
}

/**
 * What Inicio says about the next day with classes, under "Tu día".
 *
 * [Unknown] is not [None]: when the week could not be read nothing is said, rather than a day
 * that may be wrong or a claim that there are no classes.
 */
sealed interface UpcomingState {
    data object Unknown : UpcomingState

    /** Neither this week nor the next has a later class. */
    data object None : UpcomingState

    /**
     * [date] is the day, [firstStart] the time of its first class, [count] how many there are, and
     * [tomorrow] whether it is the day after today (by the app's clock, which the demo fixes).
     */
    data class Day(val date: LocalDate, val firstStart: String, val count: Int, val tomorrow: Boolean) : UpcomingState
}

/**
 * Progress through the pensum, as `GET /api/semaphore/me/summary` answers.
 *
 * Credits, not courses: the contract counts credits and the legend under the bar says "aprobados"
 * about credits. [coursesInProgress] is the one count that is about courses, and it is the one the
 * summary does not carry - see the note on [SemesterState.Ready.coursesInProgress].
 */
sealed interface SemesterState {

    /** Waiting on semaphore-service. */
    data object Loading : SemesterState

    /**
     * It could not be read. No mockup draws this, so the card says it in one line rather than
     * leaving a skeleton that never resolves.
     */
    data object Unavailable : SemesterState

    data class Ready(
        /** `currentLevel`: the semester the student is counted as being in. */
        val level: Int,
        /**
         * Courses being taken right now. `ProgressSummary` counts credits and not courses, so this
         * one is counted off `GET /api/semaphore/me`, which the Semáforo tab reads anyway.
         */
        val coursesInProgress: Int,
        val creditsPassed: Int,
        val creditsInProgress: Int,
        val creditsRemaining: Int,
        val totalCredits: Int,
        /** `percentComplete`, 0 to 100, one decimal. The card prints it rounded. */
        val percentComplete: Double,
    ) : SemesterState {

        /** Share of the bar painted green. Zero rather than a crash if the pensum has no credits. */
        val passedFraction: Float
            get() = if (totalCredits == 0) 0f else creditsPassed.toFloat() / totalCredits

        /** Share of the bar painted lime, straight after [passedFraction]. */
        val inProgressFraction: Float
            get() = if (totalCredits == 0) 0f else creditsInProgress.toFloat() / totalCredits
    }
}

/** What heads Inicio, under the greeting. */
enum class Headline {
    /** The day's classes: a student's or a professor's, who have Horario. */
    Day,

    /** An account the directory has not classified (#249): a card saying to contact TI. */
    NoRole,

    /** Staff, or a role not known yet: no day. Staff get a card that says so. */
    None,
}

/** Inicio's headline for the tabs [destinations] a role has, and whether it is an account with no role. */
fun headlineFor(destinations: List<KAppDestination>, noRole: Boolean): Headline = when {
    KAppDestination.Schedule in destinations -> Headline.Day
    noRole -> Headline.NoRole
    else -> Headline.None
}

/**
 * Which of Inicio's cards are read for [role]. The others answer `403`, and Inicio does not draw
 * them: a student has the day and the semester, a professor the day, and everybody else - staff,
 * an account with no role, a visitor - neither.
 */
data class HomeReads(val day: Boolean, val semester: Boolean)

fun homeReadsFor(role: ProfileRole?): HomeReads = HomeReads(
    day = role == ProfileRole.Student || role == ProfileRole.Professor,
    semester = role == ProfileRole.Student,
)
