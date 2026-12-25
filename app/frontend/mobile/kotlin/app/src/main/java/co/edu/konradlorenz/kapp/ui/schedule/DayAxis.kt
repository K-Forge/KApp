package co.edu.konradlorenz.kapp.ui.schedule

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.platform.LocalDensity
import co.edu.konradlorenz.kapp.ui.navigation.BarContentPadding
import kotlinx.coroutines.flow.first
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.Placement
import co.edu.konradlorenz.kapp.data.schedule.TimeAxis
import co.edu.konradlorenz.kapp.data.schedule.placementsOf
import co.edu.konradlorenz.kapp.ui.common.hexColor
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.Subject
import co.edu.konradlorenz.kapp.ui.theme.tones
import co.edu.konradlorenz.kapp.ui.theme.toned

/** One day drawn on the axis: its heading, its classes, and whether the line of "ahora" is on it. */
data class AxisDay(val heading: String, val classes: List<ClassOccurrence>, val isToday: Boolean)

/** An hour is this tall, so a 45-minute class (SINU's block) is 54 dp and still holds a name and a room. */
private val HourHeight = 72.dp
private val Gutter = 44.dp
private val MinBlock = 48.dp
private val BlockShape = RoundedCornerShape(10.dp)

private fun Int.toDp(): Dp = HourHeight * (this / 60f)

/**
 * The headings of the days on the axis, and "Sin clases" for the ones with none. They stay fixed
 * above the axis, so which day is each column, and that a day is empty, are always in view.
 */
@Composable
fun DayHeadings(days: List<AxisDay>, modifier: Modifier = Modifier) {
    Column(modifier = modifier.padding(top = 12.dp)) {
        if (days.size > 1) {
            Row(modifier = Modifier.fillMaxWidth()) {
                Box(Modifier.width(Gutter))
                days.forEach { day ->
                    Text(
                        text = day.heading,
                        modifier = Modifier.weight(1f),
                        style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.onSurface,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
        if (days.any { it.classes.isEmpty() }) {
            Row(modifier = Modifier.fillMaxWidth().padding(top = 4.dp)) {
                Box(Modifier.width(Gutter))
                days.forEach { day ->
                    Text(
                        text = if (day.classes.isEmpty()) stringResource(R.string.schedule_no_classes) else "",
                        modifier = Modifier.weight(1f),
                        fontSize = 14.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    }
}

/**
 * The days on a time axis: the hours down the left, one column per day, and a line at the time
 * now on today's. It scrolls by itself, under the controls and the headings, and opens at
 * [focus] minutes from the top of the axis, a little above it so what comes before shows.
 */
@Composable
fun DayAxis(
    axis: TimeAxis,
    days: List<AxisDay>,
    nowMinute: Int,
    buildings: Map<String, String>,
    roomNames: Map<String, String> = emptyMap(),
    focus: Int,
    focusKey: Any,
    onOpen: (ClassOccurrence) -> Unit,
    modifier: Modifier = Modifier,
    header: @Composable () -> Unit = {},
) {
    val scroll = rememberScrollState()
    val density = LocalDensity.current
    // Opens the day at its hour whenever the day, the view or the week's axis change, and not every
    // minute when the line moves: [focus] is today's time now, so it is read, never a key. A short
    // axis has nothing to scroll and stays at the top.
    val latestFocus by rememberUpdatedState(focus)
    LaunchedEffect(focusKey, axis) {
        val target = with(density) { (HourHeight * (latestFocus / 60f) - 48.dp).roundToPx() }.coerceAtLeast(0)
        snapshotFlow { scroll.maxValue }.first { it > 0 }
        scroll.scrollTo(target)
    }
    Column(
        modifier = modifier
            .verticalScroll(scroll)
            .padding(bottom = BarContentPadding)
            .navigationBarsPadding(),
    ) {
        header()
        AxisBody(axis, days, nowMinute, buildings, roomNames, onOpen)
    }
}

@Composable
private fun AxisBody(
    axis: TimeAxis,
    days: List<AxisDay>,
    nowMinute: Int,
    buildings: Map<String, String>,
    roomNames: Map<String, String>,
    onOpen: (ClassOccurrence) -> Unit,
) {
    val line = tones.borderSoft
    val nowOffset = axis.offsetOf(nowMinute)
    val nowText = "%02d:%02d".format(nowMinute / 60, nowMinute % 60)
    BoxWithConstraints(
        modifier = Modifier
            .padding(top = 8.dp)
            .fillMaxWidth()
            .height(axis.length.toDp()),
    ) {
        val columnWidth = (maxWidth - Gutter) / days.size

        axis.hours.forEach { hour ->
            val y = (hour * 60 - axis.startMinute).toDp()
            Box(
                Modifier
                    .offset(x = Gutter, y = y)
                    .width(maxWidth - Gutter)
                    .height(1.dp)
                    .background(line)
                    .clearAndSetSemantics {},
            )
            Text(
                text = "%02d:00".format(hour),
                modifier = Modifier
                    .offset(y = y - 9.dp)
                    .width(Gutter - 6.dp)
                    .clearAndSetSemantics {},
                fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.End,
            )
        }

        days.forEachIndexed { index, day ->
            placementsOf(day.classes, axis).forEach { placed ->
                val slot = (columnWidth - 4.dp) / placed.columns
                Block(
                    placed = placed,
                    narrow = placed.columns > 1 || days.size > 1,
                    building = buildings[roomKey(placed.occurrence)],
                    roomName = roomNames[roomKey(placed.occurrence)],
                    modifier = Modifier
                        .offset(
                            x = Gutter + columnWidth * index + 2.dp + slot * placed.column,
                            y = placed.top.toDp() + 1.dp,
                        )
                        .width(slot - 2.dp)
                        .height(maxOf(placed.height.toDp() - 2.dp, MinBlock)),
                    onClick = { onOpen(placed.occurrence) },
                )
            }
        }

        if (nowOffset != null) {
            days.forEachIndexed { index, day ->
                if (day.isToday) NowLine(
                    modifier = Modifier
                        .offset(x = Gutter + columnWidth * index - 4.dp, y = nowOffset.toDp() - 4.dp)
                        .width(columnWidth + 4.dp),
                    description = stringResource(R.string.schedule_axis_now, nowText),
                )
            }
        }
    }
}

/** The time now: a dot and a line across today's column, in the brand's colour, which is not an action's. */
@Composable
private fun NowLine(modifier: Modifier, description: String) {
    Row(
        modifier = modifier.semantics { contentDescription = description },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier
                .size(8.dp)
                .clip(CircleShape)
                .background(Brand.toned()),
        )
        Box(
            Modifier
                .weight(1f)
                .height(2.dp)
                .background(Brand.toned()),
        )
    }
}

/**
 * One class on the axis: its subject's colour on a rail, its name and its room. As many lines of
 * the name as the block is tall enough for; the room, and the building once the map names it,
 * always, because the row is the answer to "where".
 */
@Composable
private fun Block(
    placed: Placement,
    narrow: Boolean,
    building: String?,
    roomName: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val occurrence = placed.occurrence
    val room = occurrence.room
    val height = maxOf(placed.height.toDp() - 2.dp, MinBlock)
    val nameLines = ((height.value - 8f - 16f) / 17f).toInt().coerceIn(1, 3)
    val description = if (room == null) {
        stringResource(R.string.schedule_class_description_no_room, occurrence.courseName, occurrence.startTime, occurrence.endTime)
    } else {
        stringResource(R.string.schedule_class_description, occurrence.courseName, occurrence.startTime, occurrence.endTime, roomName ?: room)
    }
    val open = stringResource(R.string.schedule_open_class)
    Row(
        modifier = modifier
            .clip(BlockShape)
            .background(MaterialTheme.colorScheme.surface)
            .border(BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant), BlockShape)
            .clickable(onClickLabel = open, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
    ) {
        Box(
            Modifier
                .width(4.dp)
                .fillMaxHeight()
                .background(hexColor(occurrence.color, Subject)),
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 8.dp, vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(1.dp),
        ) {
            Text(
                text = occurrence.courseName,
                fontSize = if (narrow) 12.sp else 14.sp,
                lineHeight = if (narrow) 15.sp else 17.sp,
                fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = nameLines,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = when {
                    room == null -> stringResource(R.string.room_none)
                    // The building says where to walk; it needs the width a narrow column does not have.
                    roomName != null && building != null && !narrow -> stringResource(R.string.schedule_named_room_building, roomName, building)
                    roomName != null -> roomName
                    building != null && !narrow -> stringResource(R.string.schedule_room_building, room, building)
                    else -> stringResource(R.string.room_number, room)
                },
                fontSize = 12.sp,
                fontStyle = if (room == null) FontStyle.Italic else FontStyle.Normal,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}
