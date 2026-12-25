package co.edu.konradlorenz.kapp.ui.schedule

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringArrayResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.ClassRef
import co.edu.konradlorenz.kapp.data.schedule.Schedule
import co.edu.konradlorenz.kapp.data.schedule.ScheduleResult
import co.edu.konradlorenz.kapp.data.schedule.TimeAxis
import co.edu.konradlorenz.kapp.data.schedule.SpaceDetail
import co.edu.konradlorenz.kapp.data.schedule.WalkWarning
import co.edu.konradlorenz.kapp.data.schedule.WeekAgenda
import co.edu.konradlorenz.kapp.data.schedule.WeekDays
import co.edu.konradlorenz.kapp.data.schedule.leaveText
import co.edu.konradlorenz.kapp.data.schedule.walkWarnings
import co.edu.konradlorenz.kapp.data.schedule.classesPerDay
import co.edu.konradlorenz.kapp.data.schedule.emptyWeekdays
import co.edu.konradlorenz.kapp.data.schedule.listInSpanish
import co.edu.konradlorenz.kapp.data.schedule.focusMinute
import co.edu.konradlorenz.kapp.data.schedule.monthGrid
import co.edu.konradlorenz.kapp.data.schedule.timeAxisOf
import co.edu.konradlorenz.kapp.data.schedule.usesAxis
import co.edu.konradlorenz.kapp.data.schedule.ref
import co.edu.konradlorenz.kapp.ui.common.BandContentHeight
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.common.coverScrolled
import co.edu.konradlorenz.kapp.ui.common.hexColor
import co.edu.konradlorenz.kapp.ui.navigation.BarContentPadding
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.InProgress
import co.edu.konradlorenz.kapp.ui.theme.Subject
import co.edu.konradlorenz.kapp.ui.theme.toned
import co.edu.konradlorenz.kapp.ui.theme.tones
import java.time.LocalDate
import java.time.YearMonth
import kotlinx.coroutines.delay
import java.time.format.TextStyle
import java.util.Locale

private val CardShape = RoundedCornerShape(18.dp)
private val ClassShape = RoundedCornerShape(14.dp)

/**
 * Horario (issue #45), from docs/api/schedule.openapi.yaml 2.0.0.
 *
 * No mockup covers it; it is Inicio's band, card and class rows. One week is read and drawn three
 * ways: a day, two days side by side, or the seven days one under the other - a seven-column grid
 * would be too narrow to read on a phone. A class with no room says so, in its row, rather than
 * leaving the place blank. Tapping a class shows its room from the map.
 */
@Composable
fun ScheduleScreen(
    onDirections: (ClassRef) -> Unit = {},
    viewModel: ScheduleViewModel = viewModel(factory = ScheduleViewModel.Factory),
) {
    val schedule by viewModel.schedule.collectAsState()

    val scroll = rememberScrollState()

    // The line of "ahora" and the day of today follow the clock while the screen is in front: every
    // minute, and the moment the app comes back, since a timer does not run while the phone sleeps.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(viewModel, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                viewModel.refresh()
                delay(60_000L - System.currentTimeMillis() % 60_000L)
            }
        }
    }

    val week = (viewModel.week as? ScheduleResult.Ready)?.value
    val axis = week?.let { timeAxisOf(it.days.values.flatten()) }
    val shown = shownDays(week, viewModel)
    // The map names the building of every class on screen, once.
    LaunchedEffect(week, viewModel.selectedDate, viewModel.view) {
        viewModel.resolveBuildings(if (viewModel.view == ScheduleView.Week) week?.days?.values?.flatten().orEmpty() else shown.flatMap { it.second })
        // And the walk to each class that follows one in another building, for the warning.
        viewModel.resolveWalks(if (viewModel.view == ScheduleView.Week) week?.days?.values?.toList().orEmpty() else shown.map { it.second })
    }
    // Day and 2 días on the axis keep the controls and the headings fixed and scroll only the axis.
    val onAxis = week != null && axis != null && shown.isNotEmpty() && usesAxis(LocalDensity.current.fontScale)
    val testSource = (schedule as? ScheduleResult.Ready)?.value?.source == "TEST"

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        BrandBand(title = stringResource(R.string.home_shortcut_schedule))

        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .padding(top = BandContentHeight - 24.dp)
                .padding(horizontal = ScreenPadding),
        ) {
            if (onAxis && week != null && axis != null) {
                val names = stringArrayResource(R.array.weekdays)
                val axisDays = shown.map { (date, classes) ->
                    AxisDay("${names[date.dayOfWeek.value - 1]} ${date.dayOfMonth}", classes, date == viewModel.today)
                }
                WeekCard(week, viewModel)
                DayStrip(LocalDate.parse(week.weekStart), viewModel.selectedDay, viewModel.today, onSelect = viewModel::select)
                // Outside the axis: the axis opens at the current hour and a header would scroll out of sight.
                WalkWarnings(shown.flatMap { (date, classes) -> walkWarnings(classes, viewModel.walks, viewModel.nowIfToday(date)) })
                DayHeadings(axisDays)
                val focus = focusMinute(axis, shown.flatMap { it.second }, shown.any { it.first == viewModel.today }, viewModel.nowMinute)
                DayAxis(
                    axis = axis,
                    days = axisDays,
                    nowMinute = viewModel.nowMinute,
                    buildings = viewModel.buildings,
                    roomNames = viewModel.roomNames,
                    focus = focus,
                    focusKey = viewModel.selectedDate to viewModel.view,
                    onOpen = viewModel::open,
                    modifier = Modifier.weight(1f).daySwipe(viewModel::swipe),
                    header = {
                        if (testSource) TestNotice()
                    },
                )
            } else {
                val daysView = viewModel.view == ScheduleView.Day || viewModel.view == ScheduleView.TwoDays
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .then(if (daysView) Modifier.daySwipe(viewModel::swipe) else Modifier)
                        .verticalScroll(scroll)
                        .padding(bottom = BarContentPadding)
                        .navigationBarsPadding(),
                ) {
                    when (val result = viewModel.week) {
                        null -> Card {
                            CircularProgressIndicator(
                                modifier = Modifier
                                    .align(Alignment.CenterHorizontally)
                                    .padding(vertical = 32.dp),
                                color = Brand.toned(),
                            )
                        }
                        ScheduleResult.NoSchedule -> Card { Message(R.string.schedule_none) }
                        ScheduleResult.Failed -> Card {
                            Message(R.string.schedule_failed)
                            TextButton(
                                onClick = viewModel::retry,
                                modifier = Modifier.align(Alignment.CenterHorizontally),
                            ) { Text(stringResource(R.string.schedule_retry)) }
                        }
                        is ScheduleResult.Ready -> {
                            WeekCard(result.value, viewModel)
                            if (testSource) TestNotice()
                            Week(result.value, viewModel, (schedule as? ScheduleResult.Ready)?.value, axis)
                        }
                    }
                }
            }
        }

        viewModel.openClass?.let {
            ClassSheet(
                it,
                viewModel.room,
                onDismiss = viewModel::close,
                onDirections = {
                    // The sheet is left behind: Back from the directions returns to the timetable, not to it.
                    viewModel.close()
                    onDirections(it.ref())
                },
            )
        }
        // Over the content, so what scrolls up goes under the title (BrandBand).
        BrandBand(
            title = stringResource(R.string.home_shortcut_schedule),
            cover = true,
            scrolled = coverScrolled { scroll.value },
        )
    }
}

/** The week shown, the arrows to the next and the last, the views, and Hoy when another day is open. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WeekCard(week: WeekAgenda, viewModel: ScheduleViewModel) {
    val months = stringArrayResource(R.array.months_short)
    val start = LocalDate.parse(week.weekStart)
    val end = LocalDate.parse(week.weekEnd)
    val inMonth = viewModel.view == ScheduleView.Month
    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            val previous = if (inMonth) viewModel::previousMonth else viewModel::previousWeek
            val previousLabel = stringResource(if (inMonth) R.string.schedule_previous_month else R.string.schedule_previous_week)
            TextButton(
                onClick = previous,
                modifier = Modifier.semantics { contentDescription = previousLabel },
            ) { Text("‹", fontSize = 22.sp) }
            Text(
                text = if (inMonth) {
                    monthTitle(viewModel.month)
                } else {
                    stringResource(
                        R.string.schedule_week_range,
                        start.dayOfMonth,
                        months[start.monthValue - 1],
                        end.dayOfMonth,
                        months[end.monthValue - 1],
                    )
                },
                modifier = Modifier.weight(1f),
                style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onSurface,
                textAlign = TextAlign.Center,
            )
            val next = if (inMonth) viewModel::nextMonth else viewModel::nextWeek
            val nextLabel = stringResource(if (inMonth) R.string.schedule_next_month else R.string.schedule_next_week)
            TextButton(
                onClick = next,
                modifier = Modifier.semantics { contentDescription = nextLabel },
            ) { Text("›", fontSize = 22.sp) }
        }
        // A flow, so that with large text the buttons wrap onto a second line instead of being cut.
        FlowRow(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.Center,
        ) {
            ScheduleView.entries.forEach { view ->
                FilterChip(
                    selected = view == viewModel.view,
                    onClick = { viewModel.show(view) },
                    // What is chosen is not an action, so it is not pink: the brand's purple.
                    colors = FilterChipDefaults.filterChipColors(
                        selectedContainerColor = MaterialTheme.colorScheme.secondary,
                        selectedLabelColor = MaterialTheme.colorScheme.onSecondary,
                    ),
                    label = {
                        Text(
                            stringResource(
                                when (view) {
                                    ScheduleView.Day -> R.string.schedule_view_day
                                    ScheduleView.TwoDays -> R.string.schedule_view_two_days
                                    ScheduleView.Week -> R.string.schedule_view_week
                                    ScheduleView.Month -> R.string.schedule_view_month
                                },
                            ),
                        )
                    },
                )
            }
            // Hoy is an action, and only there when something else is open.
            if (!viewModel.onToday) {
                val hint = stringResource(R.string.schedule_today_hint)
                TextButton(
                    onClick = viewModel::goToToday,
                    modifier = Modifier.semantics { contentDescription = hint },
                ) { Text(stringResource(R.string.schedule_today)) }
            }
        }
    }
}

/**
 * Heads-up for a class that comes right after one in another building with less time than the walk takes.
 * The walk stops at the building, so it says "es probable que llegues tarde"; with more time it says nothing.
 */
@Composable
private fun WalkWarnings(warnings: List<WalkWarning>) {
    warnings.forEach { warning ->
        Text(
            text = stringResource(R.string.schedule_walk_warning, warning.target.courseName, leaveText(warning.advice)),
            modifier = Modifier
                .padding(top = 12.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(InProgress.copy(alpha = 0.35f))
                .padding(12.dp)
                .semantics { liveRegion = LiveRegionMode.Polite },
            fontSize = 13.sp,
            lineHeight = 18.sp,
            color = tones.onLime,
        )
    }
}

@Composable
private fun TestNotice() {
    Text(
        text = stringResource(R.string.schedule_test_notice),
        modifier = Modifier
            .padding(top = 12.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(InProgress.copy(alpha = 0.35f))
            .padding(12.dp),
        fontSize = 13.sp,
        lineHeight = 18.sp,
        color = tones.onLime,
    )
}

/** The date and classes of what Día or 2 días shows: the day open, and the next for 2 días; empty in the other views. */
private fun shownDays(week: WeekAgenda?, viewModel: ScheduleViewModel): List<Pair<LocalDate, List<ClassOccurrence>>> {
    if (week == null || viewModel.view !in listOf(ScheduleView.Day, ScheduleView.TwoDays)) return emptyList()
    val start = LocalDate.parse(week.weekStart)
    // From Sunday, Saturday and Sunday, so 2 días stays in the week.
    val first = if (viewModel.view == ScheduleView.TwoDays) viewModel.selectedDay.coerceAtMost(5) else viewModel.selectedDay
    val count = if (viewModel.view == ScheduleView.TwoDays) 2 else 1
    return (first until first + count).map { day ->
        start.plusDays(day.toLong()) to week.days[WeekDays[day]].orEmpty()
    }
}

@Composable
private fun Week(
    week: WeekAgenda,
    viewModel: ScheduleViewModel,
    schedule: Schedule?,
    axis: TimeAxis?,
) {
    val start = LocalDate.parse(week.weekStart)
    val names = stringArrayResource(R.array.weekdays)
    val classesOf = { day: Int -> week.days[WeekDays[day]].orEmpty() }
    val label = { day: Int -> "${names[day]} ${start.plusDays(day.toLong()).dayOfMonth}" }
    val building = { occurrence: ClassOccurrence -> viewModel.buildings[roomKey(occurrence)] }
    val roomName = { occurrence: ClassOccurrence -> viewModel.roomNames[roomKey(occurrence)] }

    when (viewModel.view) {
        ScheduleView.Day, ScheduleView.TwoDays -> {
            DayStrip(start, viewModel.selectedDay, viewModel.today, onSelect = viewModel::select)
            val days = shownDays(week, viewModel)
            when {
                // Large text: a row has to grow with its text, and a row as tall as its class cannot.
                !usesAxis(LocalDensity.current.fontScale) -> days.forEach { (date, classes) ->
                    if (days.size > 1) {
                        Text(
                            text = label(date.dayOfWeek.value - 1),
                            modifier = Modifier.padding(top = 12.dp),
                            style = MaterialTheme.typography.titleSmall,
                            color = MaterialTheme.colorScheme.onSurface,
                        )
                    }
                    WalkWarnings(walkWarnings(classes, viewModel.walks, viewModel.nowIfToday(date)))
                    DayColumn(classes, compact = false, building = building, roomName = roomName, onOpen = viewModel::open)
                }
                // A timetable that was read and has no class in the whole week.
                axis == null -> Text(
                    text = stringResource(R.string.schedule_no_classes_week),
                    modifier = Modifier.padding(top = 18.dp),
                    fontSize = 14.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                // On the axis the screen draws it with its own scroll, before it gets here.
                else -> Unit
            }
        }
        ScheduleView.Month -> MonthCalendar(
            month = viewModel.month,
            // Until the whole timetable is here the month draws without its marks.
            classes = schedule?.let { classesPerDay(it, viewModel.month) }.orEmpty(),
            today = viewModel.today,
            onOpen = viewModel::openDay,
        )
        ScheduleView.Week -> {
            val empty = emptyWeekdays(read = true) { classesOf(it).size }
            // The days with classes get a heading; the others are one line, not seven headings that say nothing.
            (0..6).filter { it !in empty }.forEach { day ->
                Text(
                    text = label(day),
                    modifier = Modifier
                        .padding(top = 18.dp)
                        .semantics { heading() },
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                WalkWarnings(walkWarnings(classesOf(day), viewModel.walks, viewModel.nowIfToday(start.plusDays(day.toLong()))))
                DayColumn(classesOf(day), compact = false, building = building, roomName = roomName, onOpen = viewModel::open)
            }
            if (empty.isNotEmpty()) {
                val longNames = stringArrayResource(R.array.weekdays_long)
                Text(
                    text = if (empty.size == 7) {
                        stringResource(R.string.schedule_no_classes_week)
                    } else {
                        stringResource(R.string.schedule_no_classes_on, listInSpanish(empty.map { longNames[it].lowercase() }))
                    },
                    modifier = Modifier.padding(top = 18.dp),
                    fontSize = 14.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

/**
 * The Mes view: the month in rows of seven, a dot under each day with classes - one per class, up
 * to three - and today in the brand's colour. Tapping a day opens it in Día.
 */
@Composable
private fun MonthCalendar(
    month: YearMonth,
    classes: Map<LocalDate, Int>,
    today: LocalDate,
    onOpen: (LocalDate) -> Unit,
) {
    val names = stringArrayResource(R.array.weekdays)
    Column(modifier = Modifier.padding(top = 12.dp)) {
        Row {
            names.forEach { name ->
                Text(
                    text = name,
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
            }
        }
        monthGrid(month).forEach { week ->
            Row(modifier = Modifier.padding(top = 4.dp)) {
                week.forEach { date ->
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .aspectRatio(1f),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (date != null) MonthDay(date, classes[date] ?: 0, date == today, onOpen)
                    }
                }
            }
        }
    }
}

@Composable
private fun MonthDay(date: LocalDate, classes: Int, isToday: Boolean, onOpen: (LocalDate) -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(2.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(if (isToday) Brand else Color.Transparent)
            .clickable { onOpen(date) },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            text = date.dayOfMonth.toString(),
            style = MaterialTheme.typography.bodyMedium,
            fontWeight = if (classes > 0 || isToday) FontWeight.SemiBold else FontWeight.Normal,
            color = if (isToday) Color.White else MaterialTheme.colorScheme.onSurface,
        )
        Row(
            modifier = Modifier.height(8.dp),
            horizontalArrangement = Arrangement.spacedBy(3.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            repeat(classes.coerceAtMost(3)) {
                Box(
                    modifier = Modifier
                        .size(5.dp)
                        .clip(CircleShape)
                        .background(if (isToday) Color.White else Subject),
                )
            }
        }
    }
}

/** "Septiembre 2026": the month's own name, as Colombia writes it, capitalised. */
private fun monthTitle(month: YearMonth): String {
    val name = month.month.getDisplayName(TextStyle.FULL_STANDALONE, Locale.forLanguageTag("es-CO"))
    return "${name.replaceFirstChar { it.titlecase(Locale.forLanguageTag("es-CO")) }} ${month.year}"
}

/**
 * The seven days of the week, Monday first, to pick the one the day views open on. All seven are
 * always there, with a touch target of 48 dp each: the strip takes the width the screen's margins
 * would leave it, since seven targets of that size do not fit inside them. Today is marked with a
 * dot, not a colour, so it reads without one.
 */
@Composable
private fun DayStrip(start: LocalDate, selected: Int, today: LocalDate, onSelect: (Int) -> Unit) {
    val names = stringArrayResource(R.array.weekdays)
    val longNames = stringArrayResource(R.array.weekdays_long)
    Row(
        modifier = Modifier
            .padding(top = 12.dp)
            .bleed(ScreenPadding - 4.dp)
            .fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        (0..6).forEach { day ->
            val date = start.plusDays(day.toLong())
            val isToday = date == today
            val isSelected = day == selected
            val description = stringResource(
                if (isToday) R.string.schedule_day_description_today else R.string.schedule_day_description,
                longNames[day],
                date.dayOfMonth,
            )
            val container = if (isSelected) MaterialTheme.colorScheme.secondary else MaterialTheme.colorScheme.surface
            val content = if (isSelected) MaterialTheme.colorScheme.onSecondary else MaterialTheme.colorScheme.onSurface
            Column(
                modifier = Modifier
                    .weight(1f)
                    .widthIn(min = 44.dp)
                    .heightIn(min = 56.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(container)
                    .selectable(selected = isSelected, role = Role.Tab, onClick = { onSelect(day) })
                    .clearAndSetSemantics {
                        contentDescription = description
                        this.selected = isSelected
                    }
                    .padding(vertical = 6.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Text(names[day], fontSize = 12.sp, color = content, maxLines = 1, softWrap = false)
                Text(
                    text = date.dayOfMonth.toString(),
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = content,
                    maxLines = 1,
                    softWrap = false,
                )
                Box(
                    Modifier
                        .padding(top = 2.dp)
                        .size(5.dp)
                        .clip(CircleShape)
                        .background(if (isToday) content else Color.Transparent),
                )
            }
        }
    }
}

/** Takes [extra] more room on each side than the screen's margins leave, to the edge of the screen but [ScreenPadding] less [extra]. */
private fun Modifier.bleed(extra: androidx.compose.ui.unit.Dp): Modifier = layout { measurable, constraints ->
    val both = (extra * 2).roundToPx()
    val placeable = measurable.measure(constraints.copy(minWidth = constraints.maxWidth + both, maxWidth = constraints.maxWidth + both))
    layout(constraints.maxWidth, placeable.height) { placeable.place(-both / 2, 0) }
}

@Composable
private fun DayColumn(
    classes: List<ClassOccurrence>,
    compact: Boolean,
    building: (ClassOccurrence) -> String?,
    roomName: (ClassOccurrence) -> String? = { null },
    onOpen: (ClassOccurrence) -> Unit,
) {
    Column(
        modifier = Modifier.padding(top = 10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (classes.isEmpty()) {
            Text(
                text = stringResource(R.string.schedule_no_classes),
                fontSize = 14.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        classes.forEach { ClassRow(it, compact, building(it), roomName(it), onClick = { onOpen(it) }) }
    }
}

/**
 * One class on its subject's colour rail, the colour the API assigns. The room line is always
 * there: "Sin salon asignado" in italics when SINU has none for that stretch.
 */
@Composable
private fun ClassRow(occurrence: ClassOccurrence, compact: Boolean, building: String?, roomName: String?, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(2.dp, ClassShape, ambientColor = Brand, spotColor = Brand)
            .clip(ClassShape)
            .background(MaterialTheme.colorScheme.surface)
            .clickable(onClick = onClick)
            .height(IntrinsicSize.Min)
            .heightIn(min = 64.dp),
    ) {
        // The rail runs the card's full height, however many lines the card takes.
        Box(
            Modifier
                .width(5.dp)
                .fillMaxHeight()
                .background(hexColor(occurrence.color, Subject)),
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                text = "${occurrence.startTime} – ${occurrence.endTime}",
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text = occurrence.courseName,
                fontSize = if (compact) 13.sp else 15.sp,
                lineHeight = if (compact) 16.sp else 19.sp,
                fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = if (compact) 3 else 2,
                overflow = TextOverflow.Ellipsis,
            )
            RoomLine(occurrence, compact, building, roomName)
        }
    }
}

@Composable
private fun RoomLine(occurrence: ClassOccurrence, compact: Boolean, building: String?, roomName: String?) {
    val room = occurrence.room
    Text(
        // The building the map names, once it does (#293): "Sede Principal" was on every row and said
        // nothing about where to walk. Until it does, or when it cannot, the room alone.
        text = when {
            room == null -> stringResource(R.string.room_none)
            roomName != null && building != null && !compact -> stringResource(R.string.schedule_named_room_building, roomName, building)
            roomName != null -> roomName
            building != null && !compact -> stringResource(R.string.schedule_room_building, room, building)
            else -> stringResource(R.string.room_number, room)
        },
        fontSize = 12.sp,
        fontStyle = if (room == null) FontStyle.Italic else FontStyle.Normal,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** A class in full, and where it is: the map's answer for its room, or why there is none. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ClassSheet(occurrence: ClassOccurrence, room: RoomState, onDismiss: () -> Unit, onDirections: () -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(start = 24.dp, end = 24.dp, bottom = 32.dp),
        ) {
            Text(
                text = occurrence.courseName,
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onSurface,
            )
            Text(
                text = stringResource(R.string.schedule_code_group, occurrence.sinuCode, occurrence.group),
                fontSize = 14.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(Modifier.height(12.dp))
            Detail(R.string.schedule_detail_time, "${occurrence.startTime} – ${occurrence.endTime}")
            Detail(
                R.string.schedule_detail_blocks,
                pluralStringResource(R.plurals.schedule_blocks, occurrence.blocks, occurrence.blocks),
            )
            Detail(R.string.schedule_detail_professor, occurrence.professor)
            // The building in place of the sede once the map resolves the room (#251): "Edificio
            // Central" says where to walk, "Sede Principal" does not. Never "EC-612".
            if (room is RoomState.Ready) {
                Detail(R.string.schedule_detail_building, room.space.building.name)
            } else {
                Detail(R.string.schedule_detail_sede, occurrence.sede)
            }

            Text(
                text = stringResource(R.string.schedule_where),
                modifier = Modifier.padding(top = 16.dp, bottom = 4.dp),
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.onSurface,
            )
            when (room) {
                RoomState.NoRoom -> Note(R.string.schedule_room_none_detail)
                RoomState.NotMapped -> {
                    Detail(R.string.schedule_detail_room, occurrence.room.orEmpty())
                    Note(R.string.schedule_room_not_mapped)
                }
                RoomState.Loading -> CircularProgressIndicator(modifier = Modifier.size(24.dp), color = Brand.toned())
                RoomState.NotOnMap -> {
                    Detail(R.string.schedule_detail_room, occurrence.room.orEmpty())
                    Note(R.string.schedule_room_not_on_map)
                }
                RoomState.Failed -> {
                    Detail(R.string.schedule_detail_room, occurrence.room.orEmpty())
                    Note(R.string.schedule_room_failed)
                }
                is RoomState.Ready -> Space(room.space)
            }
            // Every class with a room opens the same "Cómo llegar" as Inicio's card (#298), whatever
            // the map knows: that screen says what it does not.
            if (occurrence.room != null) {
                Button(onClick = onDirections, modifier = Modifier.padding(top = 16.dp)) {
                    Text(stringResource(R.string.directions_class_sheet_button))
                }
            }
        }
    }
}

/**
 * What the map knows about a room. Its building is drawn above, in place of the sede.
 * Accessibility only when it has been checked.
 */
@Composable
private fun Space(space: SpaceDetail) {
    Detail(R.string.schedule_detail_room, space.code)
    space.name?.let { Detail(R.string.schedule_detail_space_name, it) }
    space.typeName?.let { Detail(R.string.schedule_detail_space_type, it) }
    Detail(R.string.schedule_detail_floor, space.floor.name)
    space.capacity?.let { Detail(R.string.schedule_detail_capacity, it.toString()) }
    // UNKNOWN "must not be shown as either answer" (map.openapi.yaml): most rooms are unchecked.
    when (space.effectiveAccessibility) {
        "STEP_FREE" -> Detail(R.string.schedule_detail_access, stringResource(R.string.schedule_access_step_free))
        "STAIRS_ONLY" -> Detail(R.string.schedule_detail_access, stringResource(R.string.schedule_access_stairs))
    }
    space.note?.let { Text(it, modifier = Modifier.padding(top = 6.dp), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) }
}

@Composable
private fun Detail(@StringRes label: Int, value: String) {
    Row(modifier = Modifier.padding(vertical = 3.dp)) {
        Text(
            text = stringResource(label),
            modifier = Modifier.padding(end = 16.dp),
            fontSize = 14.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(
            text = value,
            modifier = Modifier.weight(1f),
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.onSurface,
            textAlign = TextAlign.End,
        )
    }
}

@Composable
private fun Note(@StringRes text: Int) {
    Text(
        text = stringResource(text),
        fontSize = 14.sp,
        fontStyle = FontStyle.Italic,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

@Composable
private fun Message(@StringRes text: Int) {
    Text(
        text = stringResource(text),
        modifier = Modifier.fillMaxWidth(),
        style = MaterialTheme.typography.titleMedium,
        color = MaterialTheme.colorScheme.onSurface,
        textAlign = TextAlign.Center,
    )
}

@Composable
private fun Card(content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(10.dp, CardShape, ambientColor = Brand, spotColor = Brand)
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(horizontal = 12.dp, vertical = 12.dp),
        content = content,
    )
}
