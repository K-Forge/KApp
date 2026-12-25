package co.edu.konradlorenz.kapp.ui.home

import androidx.annotation.DrawableRes
import androidx.annotation.PluralsRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.ui.common.roomText
import co.edu.konradlorenz.kapp.ui.schedule.roomKey
import co.edu.konradlorenz.kapp.data.schedule.ClassRef
import co.edu.konradlorenz.kapp.ui.common.BandContentHeight
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.common.coverScrolled
import co.edu.konradlorenz.kapp.ui.navigation.BarContentPadding
import co.edu.konradlorenz.kapp.ui.navigation.KAppDestination
import co.edu.konradlorenz.kapp.ui.navigation.MainShell
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.InProgress
import co.edu.konradlorenz.kapp.ui.theme.KAppTheme
import co.edu.konradlorenz.kapp.ui.theme.Passed
import co.edu.konradlorenz.kapp.ui.theme.Subject
import co.edu.konradlorenz.kapp.ui.theme.toned
import co.edu.konradlorenz.kapp.ui.theme.tones
import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.ClassStatus
import co.edu.konradlorenz.kapp.data.schedule.LeaveAdvice
import co.edu.konradlorenz.kapp.data.schedule.leaveText
import co.edu.konradlorenz.kapp.data.schedule.DayFocus
import co.edu.konradlorenz.kapp.data.schedule.DayItem
import co.edu.konradlorenz.kapp.data.schedule.durationWords
import co.edu.konradlorenz.kapp.data.schedule.ref
import co.edu.konradlorenz.kapp.ui.common.hexColor
import co.edu.konradlorenz.kapp.ui.theme.Subject
import androidx.lifecycle.compose.LifecycleResumeEffect
import java.time.Instant
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt

// Every measurement below is read off docs/design/mobile/HomeAndroid.dc.html, which is drawn on a
// 360x800 canvas. The pixels there are dp here.
private val CardOverlap = 24.dp
private val HeadlineCardHeight = 166.dp
private val CardShape = RoundedCornerShape(18.dp)
private val RowShape = RoundedCornerShape(14.dp)
private val TileShape = RoundedCornerShape(16.dp)

/**
 * Inicio.
 *
 * Everything that names another screen opens it through [onOpen]: the two
 * section links, "Como llegar", and the button on each of the empty states.
 *
 * The bar itself is not here: it belongs to every tab, so it lives in MainShell and this screen
 * only leaves room for it.
 *
 * The data is [SampleHomeUiState] until there is a repository behind [HomeViewModel].
 *
 * [destinations] are the tabs the profile role sees. A card about a screen the role does not have
 * is left out with it: no semester for a professor, no timetable for staff. [noRole] is an account
 * the directory gave no role (#249): its first card says to contact TI.
 */
@Composable
fun HomeScreen(
    destinations: List<KAppDestination>,
    noRole: Boolean = false,
    staff: Boolean = false,
    onOpen: (KAppDestination) -> Unit,
    onDirections: (ClassRef) -> Unit,
    modifier: Modifier = Modifier,
    onLostAndFound: (() -> Unit)? = null,
    viewModel: HomeViewModel = viewModel(factory = HomeViewModel.Factory),
) {
    // A timer does not run while the phone sleeps: coming back, the time and the date are checked.
    LifecycleResumeEffect(viewModel) {
        viewModel.refresh()
        onPauseOrDispose {}
    }
    HomeContent(
        state = viewModel.uiState,
        destinations = destinations,
        noRole = noRole,
        staff = staff,
        onOpen = onOpen,
        onDirections = onDirections,
        onRetryDay = viewModel::retryDay,
        onLostAndFound = onLostAndFound,
        modifier = modifier,
    )
}

@Composable
private fun HomeContent(
    state: HomeUiState,
    onOpen: (KAppDestination) -> Unit,
    modifier: Modifier = Modifier,
    onDirections: (ClassRef) -> Unit = {},
    onRetryDay: () -> Unit = {},
    onLostAndFound: (() -> Unit)? = null,
    destinations: List<KAppDestination> = KAppDestination.entries,
    noRole: Boolean = false,
    staff: Boolean = false,
) {
    val headline = headlineFor(destinations, noRole)
    val hasSemaphore = KAppDestination.Semaphore in destinations

    val scroll = rememberScrollState()
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        // The band runs to the very top of the display and the system paints the status bar over
        // it, which is why MainActivity forces white status icons: they are always on purple.
        HomeBand(student = state.student, photo = state.photo, onAvatar = { onOpen(KAppDestination.Profile) })

        // The band is 80 dp of content below the status bar, and the headline card climbs 24 dp
        // back into it. Starting the scrolling column 24 dp short of the band's edge puts the card
        // exactly where the mockup draws it, and makes the column the thing on top - so the card's
        // corners and its shadow land on the purple rather than behind it.
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .padding(top = BandContentHeight - CardOverlap)
                .verticalScroll(scroll)
                .padding(
                    start = ScreenPadding,
                    end = ScreenPadding,
                    bottom = BarContentPadding,
                )
                .navigationBarsPadding(),
        ) {
            if (headline == Headline.Day) {
                when (state.day) {
                    DayState.Loading -> HeadlineSkeleton()
                    DayState.NoSchedule -> NoScheduleCard(onOpen)
                    DayState.NoClassesToday -> FreeDayCard(onOpen)
                    // A card like the others, not bare text: this slot starts inside the band, and
                    // a line of grey text there landed on the purple.
                    DayState.Unavailable -> DayUnavailableCard(onRetryDay)
                    is DayState.Classes -> when (val focus = state.day.plan.focus) {
                        is DayFocus.Current -> FocusCard(focus.occurrence, state.day.building, Focus.Now, onDirections, roomName = state.day.roomNames[roomKey(focus.occurrence)])
                        is DayFocus.Upcoming -> FocusCard(
                            focus.occurrence,
                            state.day.building,
                            Focus.In(focus.startsInMinutes),
                            onDirections,
                            state.day.leave,
                            roomName = state.day.roomNames[roomKey(focus.occurrence)],
                        )
                        // Every class is over: there is nothing to walk to, but the day stays below.
                        DayFocus.AllDone, DayFocus.NoClasses -> FreeDayCard(onOpen, done = true)
                    }
                }
                Spacer(Modifier.height(16.dp))
            } else if (headline == Headline.NoRole) {
                NoRoleCard()
                Spacer(Modifier.height(16.dp))
            } else if (staff) {
                StaffCard()
                Spacer(Modifier.height(16.dp))
            } else {
                // The column starts inside the band, where the headline card overlaps it. With no
                // card (the role is not known yet) the content starts below the band's edge, as far
                // from it as it sits from the card when there is one.
                Spacer(Modifier.height(CardOverlap + 16.dp))
            }

            state.offlineSince?.let {
                OfflineNote(it)
                Spacer(Modifier.height(12.dp))
            }

            if (headline == Headline.Day) {
                DaySection(state, onOpen)
            }

            if (hasSemaphore) {
                SectionHeading(
                    title = stringResource(R.string.home_semester_title),
                    link = stringResource(R.string.home_semester_link),
                    onLink = { onOpen(KAppDestination.Semaphore) },
                )
                // Which programme the semester is of: academic.programName, read from SINU.
                state.student?.programme?.let { ProgrammeLine(it) }
                when (state.semester) {
                    SemesterState.Loading -> SemesterSkeleton()
                    SemesterState.Unavailable -> Text(
                        text = stringResource(R.string.home_semester_unavailable),
                        fontSize = 14.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    is SemesterState.Ready -> SemesterCard(state.semester)
                }
            }

            // Not a tab: something done now and then. It does not depend on the timetable or the
            // semester having been read, and it is not offered to a role the service refuses.
            if (onLostAndFound != null) {
                Spacer(Modifier.height(12.dp))
                Text(
                    text = stringResource(R.string.lostfound_more_heading),
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Spacer(Modifier.height(10.dp))
                LostFoundEntry(onLostAndFound)
            }
        }
        // Over the content, so what scrolls up goes under the greeting (BrandBand).
        HomeBand(
            student = state.student,
            photo = state.photo,
            onAvatar = { onOpen(KAppDestination.Profile) },
            cover = true,
            scrolled = coverScrolled { scroll.value },
        )
    }
}

/**
 * The band of BrandBand, with the greeting in it and the person's photo on the end, or their
 * initials when they have not picked one in Perfil. Until the profile is here it says only "Hola",
 * and the circle waits for initials to put in it.
 */
@Composable
private fun HomeBand(
    student: Student?,
    photo: ImageBitmap?,
    onAvatar: () -> Unit,
    cover: Boolean = false,
    scrolled: Dp = 0.dp,
) {
    if (student == null) {
        BrandBand(title = stringResource(R.string.home_greeting_anonymous), cover = cover, scrolled = scrolled)
        return
    }
    BrandBand(
        title = stringResource(R.string.home_greeting, student.firstName),
        cover = cover,
        scrolled = scrolled,
    ) {
        // The photo stays on this phone (LocalAvatar): user 1.x has nowhere to upload one. Tapping
        // the circle opens Perfil, which is where it is changed.
        Box(
            modifier = Modifier
                .size(34.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.18f))
                .border(1.dp, Color.White.copy(alpha = 0.28f), CircleShape)
                .clickable(onClickLabel = stringResource(R.string.home_open_profile), onClick = onAvatar),
            contentAlignment = Alignment.Center,
        ) {
            if (photo != null) {
                Image(
                    bitmap = photo,
                    contentDescription = stringResource(R.string.profile_avatar_description),
                    modifier = Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop,
                )
            } else {
                Text(
                    text = student.initials,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White,
                )
            }
        }
    }
}

/** What the card at the top says about its class: how long until it, or that it is under way. */
private sealed interface Focus {
    data class In(val minutes: Int) : Focus
    data object Now : Focus
}

/**
 * The card at the top of the screen, on its subject's colour.
 *
 * The rail colour is `ClassOccurrence.color`, which the API sends and the client only paints - see
 * the second note under "Pendientes de backend" in docs/design/mobile/README.md: if a subject can
 * come back pink, pink stops meaning "you can touch this" and the button below loses its meaning.
 * The name is what the pensum calls the course when the SINU code matches, and what SINU sent
 * otherwise; it is drawn as it is, never re-cased.
 */
@Composable
private fun FocusCard(
    occurrence: ClassOccurrence,
    building: String?,
    focus: Focus,
    onDirections: (ClassRef) -> Unit,
    leave: LeaveAdvice.At? = null,
    roomName: String? = null,
) {
    RailCard(rail = hexColor(occurrence.color, Subject), railWidth = 6.dp, shape = CardShape, elevation = 10.dp) {
        Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
            // Purple on green, never white: the lime is 1.5:1 against it.
            Text(
                text = when (focus) {
                    is Focus.In -> stringResource(R.string.home_focus_in, durationWords(focus.minutes))
                    Focus.Now -> stringResource(R.string.home_focus_now, occurrence.endTime)
                },
                modifier = Modifier
                    .clip(RoundedCornerShape(9.dp))
                    .background(InProgress.copy(alpha = 0.32f))
                    .padding(horizontal = 9.dp, vertical = 5.dp),
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                color = tones.onLime,
            )
            Spacer(Modifier.height(8.dp))
            Text(
                text = occurrence.courseName,
                style = MaterialTheme.typography.titleLarge.copy(lineHeight = 28.sp),
                color = MaterialTheme.colorScheme.onSurface,
            )
            Spacer(Modifier.height(2.dp))
            Text(
                text = stringResource(
                    R.string.home_next_when_where,
                    occurrence.startTime,
                    occurrence.endTime,
                    roomText(occurrence.room, roomName, building ?: occurrence.sede),
                ),
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            // When to leave, only when the map gave the walk from the class before; always an estimate.
            leave?.let {
                Spacer(Modifier.height(6.dp))
                Text(
                    text = leaveText(it),
                    fontSize = 14.sp,
                    lineHeight = 20.sp,
                    fontWeight = FontWeight.Medium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }
            Spacer(Modifier.height(12.dp))
            DirectionsButton(onClick = { onDirections(occurrence.ref()) })
        }
    }
}

/**
 * "Como llegar".
 *
 * The only pink thing on the card, so the only thing on the card that is touchable. It opens the
 * map, which for now lists the buildings: centring on the room comes with the interactive map.
 */
@Composable
private fun DirectionsButton(onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(44.dp)
            .clip(RowShape)
            .clickable(onClick = onClick)
            .background(MaterialTheme.colorScheme.primary)
            .padding(horizontal = 18.dp),
        horizontalArrangement = Arrangement.spacedBy(7.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            painter = painterResource(R.drawable.ic_pin),
            contentDescription = null,
            modifier = Modifier.size(17.dp),
            tint = Color.White,
        )
        Text(
            text = stringResource(R.string.home_directions),
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
            color = Color.White,
        )
    }
}

/**
 * A day with a schedule and nothing on it - or, with [done], nothing left on it.
 *
 * Same height as the card it replaces, so what is under it does not jump between one
 * student's screen and another's.
 */
@Composable
private fun FreeDayCard(onOpen: (KAppDestination) -> Unit, done: Boolean = false) {
    CenteredCard(height = HeadlineCardHeight) {
        IconBubble(R.drawable.ic_free_day, colour = InProgress, alpha = 0.30f, iconColour = tones.onLime)
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(if (done) R.string.home_done_title else R.string.home_free_day_title),
            style = MaterialTheme.typography.titleMedium.copy(lineHeight = 20.sp),
            color = MaterialTheme.colorScheme.onSurface,
        )
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(R.string.home_free_day_link),
            // The padding sits inside the clickable, so it widens the tap area rather than only
            // the text.
            modifier = Modifier
                .clickable { onOpen(KAppDestination.Schedule) }
                .padding(horizontal = 12.dp, vertical = 6.dp),
            fontSize = 15.sp,
            lineHeight = 18.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.primary,
        )
    }
}

/** `day` could not be read: no network, or the service did not answer. */
/** An account with no role (#249): nothing academic to show, and who can fix that. */
@Composable
private fun NoRoleCard() {
    CenteredCard(height = HeadlineCardHeight) {
        IconBubble(R.drawable.ic_person, colour = Brand.toned(), alpha = 0.16f)
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(R.string.home_no_role),
            style = MaterialTheme.typography.titleMedium.copy(lineHeight = 20.sp),
            color = MaterialTheme.colorScheme.onSurface,
            textAlign = TextAlign.Center,
        )
    }
}

/** Staff have no timetable: Inicio says so and where the rest is, as iOS does. */
@Composable
private fun StaffCard() {
    CenteredCard(height = HeadlineCardHeight) {
        IconBubble(R.drawable.ic_person, colour = Brand.toned(), alpha = 0.16f)
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(R.string.home_staff_title),
            style = MaterialTheme.typography.titleMedium.copy(lineHeight = 20.sp),
            color = MaterialTheme.colorScheme.onSurface,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(4.dp))
        Text(
            text = stringResource(R.string.home_staff_body),
            fontSize = 14.sp,
            lineHeight = 20.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun DayUnavailableCard(onRetry: () -> Unit) {
    CenteredCard(height = HeadlineCardHeight) {
        IconBubble(R.drawable.ic_calendar, colour = Subject.toned(), alpha = 0.16f)
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(R.string.home_day_unavailable),
            style = MaterialTheme.typography.titleMedium.copy(lineHeight = 20.sp),
            color = MaterialTheme.colorScheme.onSurface,
        )
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(R.string.home_day_retry),
            modifier = Modifier
                .clickable(onClick = onRetry)
                .padding(horizontal = 12.dp, vertical = 6.dp),
            fontSize = 15.sp,
            lineHeight = 18.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.primary,
        )
    }
}

/**
 * A student who has never built a schedule - `day` answers 404.
 *
 * Not an error: a 404 here means there is nothing to show yet, so the card asks for the missing
 * work instead of reporting a failure.
 */
@Composable
private fun NoScheduleCard(onOpen: (KAppDestination) -> Unit) {
    CenteredCard(height = 208.dp) {
        IconBubble(R.drawable.ic_calendar_plus, colour = Subject.toned(), alpha = 0.16f)
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(R.string.home_no_schedule_title),
            style = MaterialTheme.typography.titleMedium.copy(lineHeight = 20.sp),
            color = MaterialTheme.colorScheme.onSurface,
        )
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(R.string.home_no_schedule_body),
            fontSize = 14.sp,
            lineHeight = 19.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Spacer(Modifier.height(14.dp))
        Box(
            modifier = Modifier
                .height(44.dp)
                .clip(RowShape)
                .clickable { onOpen(KAppDestination.Schedule) }
                .background(MaterialTheme.colorScheme.primary)
                .padding(horizontal = 18.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = stringResource(R.string.home_no_schedule_action),
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                color = Color.White,
            )
        }
    }
}

/** The headline card before schedule-service has answered. */
@Composable
private fun HeadlineSkeleton() {
    val loading = stringResource(R.string.home_loading)
    Panel(elevation = 10.dp) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(HeadlineCardHeight)
                .padding(18.dp)
                // One label for the whole card: a screen reader has nothing to read out of four
                // grey bars.
                .semantics { contentDescription = loading },
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            SkeletonBar(width = 104.dp, height = 11.dp, radius = 6.dp)
            SkeletonBar(width = 188.dp, height = 20.dp, radius = 7.dp)
            SkeletonBar(width = 236.dp, height = 13.dp, color = tones.borderSoft, radius = 6.dp)
            SkeletonBar(width = 142.dp, height = 44.dp, color = tones.borderSoft, radius = 14.dp)
        }
    }
}

/**
 * A section title with its link on the right.
 *
 * The mockup draws the row 22 dp tall with 22 above and 10 below. Here the link carries 8 dp of
 * padding so it is something a thumb can hit, which grows the row to about 34; the air above and
 * below is taken back down to keep the block the height the mockup gives it.
 */
@Composable
private fun SectionHeading(title: String, link: String, onLink: () -> Unit) {
    Spacer(Modifier.height(12.dp))
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 22.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium,
            color = MaterialTheme.colorScheme.onSurface,
        )
        Text(
            text = link,
            modifier = Modifier
                .clickable(onClick = onLink)
                .padding(horizontal = 6.dp, vertical = 8.dp),
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.primary,
        )
    }
    Spacer(Modifier.height(6.dp))
}

/**
 * The programme, between the heading and the semester card. Not in the mockup, which predates
 * user 1.0.0; issue #47 asks for it on Inicio, and under the semester is where it explains
 * something.
 */
@Composable
private fun ProgrammeLine(programme: String) {
    Text(
        text = programme,
        modifier = Modifier.padding(bottom = 8.dp),
        fontSize = 13.sp,
        lineHeight = 16.sp,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/**
 * "Sin conexión · datos de las 07:42": what is on Inicio is the copy saved then, because the phone
 * has no network now (#232). Small and grey: the data is still right, only not fresh.
 */
@Composable
private fun OfflineNote(savedAt: Long) {
    val time = remember(savedAt) {
        Instant.ofEpochMilli(savedAt).atZone(ZoneId.systemDefault()).toLocalTime()
            .format(DateTimeFormatter.ofPattern("HH:mm"))
    }
    Text(
        text = stringResource(R.string.home_offline_note, time),
        modifier = Modifier.fillMaxWidth(),
        fontSize = 12.sp,
        lineHeight = 16.sp,
        textAlign = TextAlign.Center,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/** Credits through the pensum: passed, being taken, and the rest of the track. */
@Composable
@OptIn(ExperimentalLayoutApi::class)
private fun SemesterCard(semester: SemesterState.Ready) {
    Panel(elevation = 2.dp) {
        Column(modifier = Modifier.padding(14.dp)) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    // A minimum, not a fixed height: at 1.5x the two lines are taller than 34 dp.
                    .heightIn(min = 34.dp),
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        text = stringResource(R.string.home_semester_level, semester.level),
                        style = MaterialTheme.typography.labelLarge.copy(lineHeight = 18.sp),
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                    Text(
                        text = pluralStringResource(
                            R.plurals.home_semester_courses,
                            semester.coursesInProgress,
                            semester.coursesInProgress,
                        ),
                        fontSize = 13.sp,
                        lineHeight = 16.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Text(
                    // 78.9 is printed as 79: one decimal of a percentage is noise at this size.
                    text = stringResource(
                        R.string.home_semester_percent,
                        semester.percentComplete.roundToInt(),
                    ),
                    fontSize = 26.sp,
                    lineHeight = 28.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.5).sp,
                    color = Brand.toned(),
                )
            }
            Spacer(Modifier.height(12.dp))
            ProgressBar(semester)
            Spacer(Modifier.height(12.dp))
            // The unit once, over the three figures, rather than "créditos" in each of them (#232).
            Text(
                text = stringResource(R.string.home_semester_credits),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(Modifier.height(4.dp))
            // No fixed height: 12 sp text needs about 16 dp, more with the system font scaled up,
            // and a 14 dp row cut the descenders off every label. A flow row, so a large system
            // font wraps the three figures instead of cutting the last one off.
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Legend(Passed, R.plurals.home_credits_passed, semester.creditsPassed)
                Legend(InProgress, R.plurals.home_credits_in_progress, semester.creditsInProgress)
                Legend(MaterialTheme.colorScheme.outlineVariant, R.plurals.home_credits_remaining, semester.creditsRemaining)
            }
        }
    }
}

/**
 * Green for passed, lime for being taken, and the grey track showing through for the rest.
 *
 * The segments are weights rather than fractions of the width: inside a Row a second child asking
 * for a fraction would be measuring against what is left, not against the whole bar. A zero-credit
 * segment is left out, because a weight has to be greater than zero.
 */
@Composable
private fun ProgressBar(semester: SemesterState.Ready) {
    val passed = semester.passedFraction
    val inProgress = semester.inProgressFraction
    val rest = 1f - passed - inProgress
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(8.dp)
            .clip(RoundedCornerShape(4.dp))
            .background(MaterialTheme.colorScheme.outlineVariant),
    ) {
        if (passed > 0f) {
            Box(Modifier.weight(passed).fillMaxHeight().background(Passed))
        }
        if (inProgress > 0f) {
            Box(Modifier.weight(inProgress).fillMaxHeight().background(InProgress))
        }
        if (rest > 0f) {
            Spacer(Modifier.weight(rest))
        }
    }
}

@Composable
private fun Legend(colour: Color, @PluralsRes label: Int, credits: Int) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier
                .size(8.dp)
                .clip(CircleShape)
                .background(colour),
        )
        Text(
            text = pluralStringResource(label, credits, credits),
            fontSize = 12.sp,
            lineHeight = 16.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
        )
    }
}

/** The semester card before semaphore-service has answered. */
@Composable
private fun SemesterSkeleton() {
    val loading = stringResource(R.string.home_loading)
    Panel(elevation = 2.dp) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp)
                .semantics { contentDescription = loading },
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                SkeletonBar(width = 96.dp, height = 14.dp, radius = 7.dp)
                SkeletonBar(width = 54.dp, height = 22.dp, radius = 7.dp)
            }
            SkeletonBar(width = null, height = 10.dp, color = tones.borderSoft, radius = 5.dp)
            SkeletonBar(width = 220.dp, height = 11.dp, color = tones.borderSoft, radius = 6.dp)
        }
    }
}

/**
 * "Tu día" and what follows it: today's classes in order, the finished ones muted, the free time
 * between them, and then the next day with classes. Only what the timetable says.
 */
@Composable
private fun DaySection(state: HomeUiState, onOpen: (KAppDestination) -> Unit) {
    val classes = state.day as? DayState.Classes
    if (classes != null) {
        SectionHeading(
            title = stringResource(R.string.home_day_title),
            link = stringResource(R.string.home_rest_link),
            onLink = { onOpen(KAppDestination.Schedule) },
        )
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            classes.plan.items.forEach { item ->
                when (item) {
                    is DayItem.Gap -> GapRow(item.minutes)
                    is DayItem.Lesson -> LessonRow(item.occurrence, item.status, classes.roomNames[roomKey(item.occurrence)])
                }
            }
        }
    }
    // Said once the timetable is known: not while it loads, and never for a read that failed.
    if (state.day is DayState.Classes || state.day == DayState.NoClassesToday) {
        UpcomingCard(state.upcoming)
    }
}

@Composable
private fun GapRow(minutes: Int) {
    Text(
        text = stringResource(R.string.home_day_gap, durationWords(minutes)),
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 18.dp),
        fontSize = 13.sp,
        lineHeight = 16.sp,
        // Placeholder grey is 2.7:1 on white; this one is 5.2:1 or more in light and dark.
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/** One class of today. A finished one is muted and says when it ended. */
@Composable
private fun LessonRow(occurrence: ClassOccurrence, status: ClassStatus, roomName: String?) {
    val muted = status == ClassStatus.Finished
    RailCard(
        rail = hexColor(occurrence.color, Subject).let { if (muted) it.copy(alpha = 0.4f) else it },
        railWidth = 4.dp,
        shape = RowShape,
        elevation = if (muted) 0.dp else 2.dp,
    ) {
        Row(
            modifier = Modifier
                .heightIn(min = 58.dp)
                .padding(horizontal = 14.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Wide enough for "10:30" at any text size: it grows with the font, never wraps.
            Column(modifier = Modifier.widthIn(min = 42.dp)) {
                Text(
                    text = occurrence.startTime,
                    fontSize = 13.sp,
                    lineHeight = 16.sp,
                    fontWeight = FontWeight.SemiBold,
                    softWrap = false,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Text(
                    text = occurrence.endTime,
                    fontSize = 12.sp,
                    lineHeight = 15.sp,
                    softWrap = false,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = occurrence.courseName,
                    style = MaterialTheme.typography.labelLarge.copy(lineHeight = 18.sp),
                    // A finished class is quieter by its soft colour, not by fading the text under 4.5:1.
                    color = if (muted) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
                    maxLines = 2,
                )
                Text(
                    text = when (status) {
                        ClassStatus.Finished -> stringResource(R.string.home_day_finished, occurrence.endTime)
                        ClassStatus.Current -> stringResource(
                            R.string.home_day_current,
                            occurrence.endTime,
                            roomText(occurrence.room, roomName, null),
                        )
                        ClassStatus.Upcoming -> roomText(occurrence.room, roomName, null)
                    },
                    fontSize = 12.sp,
                    lineHeight = 15.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * "Mañana", or the next day with classes: when the first one starts and how many there are. With
 * [UpcomingState.Unknown] nothing is drawn: a day that may be wrong is worse than none.
 */
@Composable
private fun UpcomingCard(upcoming: UpcomingState) {
    if (upcoming == UpcomingState.Unknown) return
    Spacer(Modifier.height(16.dp))
    Panel(elevation = 2.dp, shape = RowShape) {
        Column(modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
            when (upcoming) {
                is UpcomingState.Day -> {
                    Text(
                        text = upcomingTitle(upcoming),
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                    Text(
                        text = if (upcoming.count > 1) {
                            stringResource(R.string.home_upcoming_first_count, upcoming.firstStart, upcoming.count)
                        } else {
                            stringResource(R.string.home_upcoming_first, upcoming.firstStart)
                        },
                        fontSize = 14.sp,
                        lineHeight = 20.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                else -> Text(
                    text = stringResource(R.string.home_upcoming_none),
                    fontSize = 14.sp,
                    lineHeight = 20.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

/** "Mañana", or "Martes 22" for any later day. */
@Composable
private fun upcomingTitle(upcoming: UpcomingState.Day): String {
    if (upcoming.tomorrow) return stringResource(R.string.home_upcoming_tomorrow)
    val date = upcoming.date
    val weekday = date.dayOfWeek.getDisplayName(TextStyle.FULL, Locale("es", "CO"))
        .replaceFirstChar { it.uppercase() }
    return stringResource(R.string.home_upcoming_day, weekday, date.dayOfMonth)
}

// ---------------------------------------------------------------------------------------------
// Shapes the screen repeats.
// ---------------------------------------------------------------------------------------------

/** The way into lost and found (#379): a row at the end of Inicio that opens a screen with a way back. */
@Composable
private fun LostFoundEntry(onClick: () -> Unit) {
    Panel(elevation = 4.dp, shape = RowShape) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 72.dp)
                .clickable(onClick = onClick)
                .padding(horizontal = 14.dp, vertical = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier
                    .size(44.dp)
                    .clip(RoundedCornerShape(13.dp))
                    .background(Brand.toned().copy(alpha = 0.14f)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    painter = painterResource(R.drawable.ic_lost_object),
                    contentDescription = null,
                    modifier = Modifier.size(24.dp),
                    tint = Brand.toned(),
                )
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = stringResource(R.string.lostfound_entry_title),
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Text(
                    text = stringResource(R.string.lostfound_entry_body),
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

/** A white card with the shadow the mockup gives it. */
@Composable
private fun Panel(
    elevation: Dp,
    shape: RoundedCornerShape = CardShape,
    content: @Composable () -> Unit,
) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(elevation, shape, ambientColor = Brand, spotColor = Brand)
            .clip(shape)
            .background(MaterialTheme.colorScheme.surface),
    ) {
        content()
    }
}

/**
 * A card with a coloured rail down its left edge.
 *
 * `IntrinsicSize.Min` rather than a fixed height: the rail has to run the full height of whatever
 * the text turns out to be, and at the default font scale that height is the one the mockup draws.
 */
@Composable
private fun RailCard(
    rail: Color,
    railWidth: Dp,
    shape: RoundedCornerShape,
    elevation: Dp,
    content: @Composable () -> Unit,
) {
    Panel(elevation = elevation, shape = shape) {
        Row(modifier = Modifier.height(IntrinsicSize.Min)) {
            Box(
                Modifier
                    .width(railWidth)
                    .fillMaxHeight()
                    .background(rail),
            )
            content()
        }
    }
}

/** The two empty states: a bubble, a line or two, and something to do about it. */
@Composable
private fun CenteredCard(height: Dp, content: @Composable () -> Unit) {
    Panel(elevation = 10.dp) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(height)
                .padding(horizontal = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            content()
        }
    }
}

/**
 * A 48 dp disc of a colour at low opacity, with an icon in it.
 *
 * [iconColour] is separate because the free day draws a purple lamp on lime: white and lime are
 * 1.5:1, and so are lime on lime.
 */
@Composable
private fun IconBubble(
    @DrawableRes icon: Int,
    colour: Color,
    alpha: Float,
    iconColour: Color = colour,
) {
    Box(
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .background(colour.copy(alpha = alpha)),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            painter = painterResource(icon),
            contentDescription = null,
            modifier = Modifier.size(24.dp),
            tint = iconColour,
        )
    }
}

/** One grey bar of a skeleton. A null width fills the row. */
@Composable
private fun SkeletonBar(
    width: Dp?,
    height: Dp,
    color: Color = MaterialTheme.colorScheme.outlineVariant,
    radius: Dp = height / 2,
) {
    val sizing = if (width == null) Modifier.fillMaxWidth() else Modifier.width(width)
    Box(
        sizing
            .height(height)
            .clip(RoundedCornerShape(radius))
            .background(color),
    )
}

// ---------------------------------------------------------------------------------------------
// The four states, at the size the mockups are drawn at.
// ---------------------------------------------------------------------------------------------

/** The shell is in the previews because the bar is part of what the mockup draws. */
@Composable
private fun HomePreview(state: HomeUiState) {
    KAppTheme {
        MainShell(current = KAppDestination.Home, onSelect = {}) {
            HomeContent(state = state, onOpen = {})
        }
    }
}

@Preview(name = "Inicio", showBackground = true, widthDp = 360, heightDp = 800)
@Composable
private fun HomeScreenPreview() {
    HomePreview(SampleHomeUiState)
}

@Preview(name = "Inicio · cargando", showBackground = true, widthDp = 360, heightDp = 800)
@Composable
private fun HomeLoadingPreview() {
    HomePreview(
        SampleHomeUiState.copy(day = DayState.Loading, semester = SemesterState.Loading),
    )
}

@Preview(name = "Inicio · hoy sin clases", showBackground = true, widthDp = 360, heightDp = 800)
@Composable
private fun HomeFreeDayPreview() {
    HomePreview(SampleHomeUiState.copy(day = DayState.NoClassesToday))
}

@Preview(name = "Inicio · sin horario", showBackground = true, widthDp = 360, heightDp = 800)
@Composable
private fun HomeNoSchedulePreview() {
    HomePreview(SampleHomeUiState.copy(day = DayState.NoSchedule))
}
