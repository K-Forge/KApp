package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.lostfound.Category
import co.edu.konradlorenz.kapp.data.lostfound.HandInField
import co.edu.konradlorenz.kapp.data.lostfound.HandInForm
import co.edu.konradlorenz.kapp.data.lostfound.HandInIssue
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.foundOnText
import co.edu.konradlorenz.kapp.data.map.Building
import co.edu.konradlorenz.kapp.data.map.FloorSpace
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import kotlinx.coroutines.delay
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneOffset

/**
 * Handing an object in (#379). The code is the last field: Reception gives it when the object is handed over,
 * and a send spends it, so everything else is right before it is typed. What was written stays through every
 * refusal. The code is held in `remember`, never `rememberSaveable`: a recreated screen asks for it again
 * rather than keep it in saved state, and the field is a password-type field so the keyboard neither suggests
 * nor learns it.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun HandInScreen(
    controller: HandInController,
    categories: Options<Category>,
    buildings: Options<Building>,
    onRetryOptions: () -> Unit,
    loadSpaces: suspend (building: String, floor: String) -> List<FloorSpace>?,
    onClose: (seeHandedIn: Boolean) -> Unit,
) {
    var categoryCode by rememberSaveable { mutableStateOf<String?>(null) }
    var description by rememberSaveable { mutableStateOf("") }
    var buildingCode by rememberSaveable { mutableStateOf<String?>(null) }
    var floorCode by rememberSaveable { mutableStateOf<String?>(null) }
    var spaceCode by rememberSaveable { mutableStateOf<String?>(null) }
    var foundAtMillis by rememberSaveable { mutableLongStateOf(Instant.now().toEpochMilli()) }
    // Not saved: see above.
    var code by remember { mutableStateOf("") }
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    var asking by rememberSaveable { mutableStateOf(false) }

    val state = controller.state
    val busy = state == HandInState.Sending || state == HandInState.Checking
    val finished = state == HandInState.Sent
    val dirty = description.isNotBlank() || categoryCode != null || buildingCode != null || code.isNotBlank()
    val form = HandInForm(code, categoryCode, description, buildingCode, floorCode, spaceCode, Instant.ofEpochMilli(foundAtMillis))
    val edited = { controller.edit() }
    val building = (buildings as? Options.Ready)?.values?.firstOrNull { it.code == buildingCode }

    val requestClose = {
        when {
            busy -> Unit
            dirty && !finished && state != HandInState.Unsure -> asking = true
            else -> onClose(false)
        }
    }
    BackHandler(onBack = requestClose)

    // One tick a second, also when the app comes back from the background: the wait is measured with the
    // monotonic clock, so the first tick after resuming shows what is really left.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(state == HandInState.Waiting) {
        if (state != HandInState.Waiting) return@LaunchedEffect
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (controller.state == HandInState.Waiting) {
                controller.tick()
                delay(1000)
            }
        }
    }

    if (asking) {
        AlertDialog(
            onDismissRequest = { asking = false },
            title = { Text(stringResource(R.string.lostfound_handin_discard_title)) },
            text = { Text(stringResource(R.string.lostfound_handin_discard_body)) },
            confirmButton = {
                TextButton(onClick = { asking = false; onClose(false) }, modifier = Modifier.heightIn(min = 48.dp)) {
                    Text(stringResource(R.string.lostfound_claim_discard), fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { asking = false }, modifier = Modifier.heightIn(min = 48.dp)) {
                    Text(stringResource(R.string.lostfound_claim_keep))
                }
            },
        )
    }

    val back = stringResource(R.string.lostfound_back)
    Column(modifier = Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        BrandBand(
            title = stringResource(R.string.lostfound_handin_title),
            leading = {
                TextButton(
                    onClick = requestClose,
                    enabled = !busy,
                    modifier = Modifier.semantics { contentDescription = back },
                ) { Text("‹", fontSize = 26.sp, color = Color.White) }
            },
        )
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .imePadding()
                .navigationBarsPadding()
                .padding(horizontal = ScreenPadding, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            if (state == HandInState.Sent) {
                Sent(onSee = { onClose(true) }, onClose = { onClose(false) })
                return@Column
            }
            val issues = (state as? HandInState.Editing)?.issues.orEmpty()
            val locked = busy || state == HandInState.Waiting
            Text(
                stringResource(R.string.lostfound_handin_intro),
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Field(stringResource(R.string.lostfound_handin_category), issues[HandInField.Category], 0) {
                PickButton(
                    value = (categories as? Options.Ready)?.values?.firstOrNull { it.code == categoryCode }?.name,
                    placeholder = stringResource(R.string.lostfound_handin_category_pick),
                    enabled = !locked,
                    onClick = { open = "category" },
                )
            }
            Field(stringResource(R.string.lostfound_handin_description), issues[HandInField.Description], form.trimmedDescription.length) {
                OutlinedTextField(
                    value = description,
                    onValueChange = { description = it; edited() },
                    enabled = !locked,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 120.dp),
                    isError = issues[HandInField.Description] != null,
                    supportingText = {
                        Text(stringResource(R.string.lostfound_claim_counter, form.trimmedDescription.length, HandInForm.DESCRIPTION_MAX))
                    },
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                )
            }
            Field(stringResource(R.string.lostfound_handin_place), issues[HandInField.Place], 0) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    PickButton(
                        value = building?.name,
                        placeholder = stringResource(R.string.lostfound_handin_building_pick),
                        enabled = !locked,
                        onClick = { open = "building" },
                    )
                    if (building != null && building.floors.isNotEmpty()) {
                        PickButton(
                            value = building.floors.firstOrNull { it.code == floorCode }?.name,
                            placeholder = stringResource(R.string.lostfound_handin_floor_pick),
                            enabled = !locked,
                            onClick = { open = "floor" },
                        )
                    }
                    if (buildingCode != null && floorCode != null) {
                        SpacePicker(buildingCode.orEmpty(), floorCode.orEmpty(), spaceCode, loadSpaces, enabled = !locked) {
                            spaceCode = it
                            edited()
                        }
                    }
                }
            }
            Field(stringResource(R.string.lostfound_handin_when), issues[HandInField.FoundAt], 0) {
                WhenButton(foundAtMillis, enabled = !locked) { foundAtMillis = it; edited() }
            }
            Field(stringResource(R.string.lostfound_handin_code), issues[HandInField.Code], 0) {
                OutlinedTextField(
                    value = code,
                    onValueChange = { code = it; edited() },
                    enabled = !locked,
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    isError = issues[HandInField.Code] != null,
                    textStyle = MaterialTheme.typography.titleMedium.copy(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.SemiBold),
                    // A password-type field: no suggestions, no learning by the keyboard, no history.
                    keyboardOptions = KeyboardOptions(
                        capitalization = KeyboardCapitalization.Characters,
                        autoCorrectEnabled = false,
                        keyboardType = KeyboardType.Password,
                    ),
                    supportingText = { Text(stringResource(R.string.lostfound_handin_code_hint)) },
                )
            }
            Status(controller, state)
            Actions(controller, state, busy, locked, onSend = { controller.send(form) }, onSee = { onClose(true) })
        }
    }

    if (open != null) {
        ModalBottomSheet(onDismissRequest = { open = null }) {
            Column(modifier = Modifier.padding(start = 8.dp, end = 8.dp, bottom = 24.dp)) {
                when (open) {
                    "category" -> Choices(
                        title = stringResource(R.string.lostfound_handin_category),
                        all = stringResource(R.string.lostfound_handin_category_pick),
                        options = categories,
                        name = { it.name },
                        code = { it.code },
                        chosen = categoryCode,
                        onChoose = { categoryCode = it; open = null; edited() },
                        onRetry = onRetryOptions,
                    )
                    "building" -> Choices(
                        title = stringResource(R.string.lostfound_handin_place),
                        all = stringResource(R.string.lostfound_handin_building_pick),
                        options = buildings,
                        name = { it.name },
                        code = { it.code },
                        chosen = buildingCode,
                        onChoose = { buildingCode = it; floorCode = null; spaceCode = null; open = null; edited() },
                        onRetry = onRetryOptions,
                    )
                    "floor" -> Choices(
                        title = stringResource(R.string.lostfound_handin_floor_pick),
                        all = stringResource(R.string.lostfound_handin_floor_none),
                        options = Options.Ready(building?.floors.orEmpty().sortedBy { it.level }),
                        name = { it.name },
                        code = { it.code },
                        chosen = floorCode,
                        onChoose = { floorCode = it; spaceCode = null; open = null; edited() },
                        onRetry = {},
                    )
                }
            }
        }
    }
}

/** A field with its title and, when the form refused it, the reason under it, announced politely. */
@Composable
private fun Field(title: String, issue: HandInIssue?, length: Int, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, style = MaterialTheme.typography.titleSmall)
        content()
        if (issue != null) {
            Text(
                text = issueText(issue, length),
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                fontSize = 13.sp,
                lineHeight = 18.sp,
                color = MaterialTheme.colorScheme.error,
            )
        }
    }
}

@Composable
private fun issueText(issue: HandInIssue, length: Int): String = when (issue) {
    HandInIssue.CategoryMissing -> stringResource(R.string.lostfound_handin_issue_category)
    HandInIssue.DescriptionShort -> stringResource(R.string.lostfound_handin_issue_short, HandInForm.DESCRIPTION_MIN, length)
    HandInIssue.DescriptionLong -> stringResource(R.string.lostfound_handin_issue_long, HandInForm.DESCRIPTION_MAX)
    HandInIssue.PlaceMissing -> stringResource(R.string.lostfound_handin_issue_place)
    HandInIssue.FoundInTheFuture -> stringResource(R.string.lostfound_handin_issue_future)
    HandInIssue.FoundTooLongAgo -> stringResource(R.string.lostfound_handin_issue_old)
    HandInIssue.CodeShape -> stringResource(R.string.lostfound_handin_issue_code_shape)
    // One text for wrong, expired and used: the service does not say which, and neither do we.
    HandInIssue.CodeRejected -> stringResource(R.string.lostfound_handin_issue_code_rejected)
    is HandInIssue.Server -> issue.message ?: stringResource(R.string.lostfound_handin_issue_server)
}

@Composable
private fun PickButton(value: String?, placeholder: String, enabled: Boolean, onClick: () -> Unit) {
    OutlinedButton(onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(
            text = value ?: placeholder,
            modifier = Modifier.weight(1f),
            textAlign = TextAlign.Start,
            color = if (value == null) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
        )
        Text("▾", color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** The space is optional: without the map's list the form goes on with the floor. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SpacePicker(
    building: String,
    floor: String,
    chosen: String?,
    loadSpaces: suspend (String, String) -> List<FloorSpace>?,
    enabled: Boolean,
    onChoose: (String?) -> Unit,
) {
    var spaces by remember(building, floor) { mutableStateOf<Options<FloorSpace>>(Options.Loading) }
    var attempt by remember(building, floor) { mutableStateOf(0) }
    var open by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(building, floor, attempt) {
        spaces = Options.Loading
        val read = loadSpaces(building, floor)
        spaces = if (read == null) Options.Failed(LostFoundProblem.Failed) else Options.Ready(read.sortedBy { it.name })
    }
    when (val current = spaces) {
        Options.Loading -> Text(
            stringResource(R.string.lostfound_handin_spaces_loading),
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        )
        is Options.Failed -> Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.lostfound_handin_spaces_failed),
                modifier = Modifier.weight(1f),
                fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            TextButton(onClick = { attempt++ }, modifier = Modifier.heightIn(min = 48.dp)) { Text(stringResource(R.string.lostfound_retry)) }
        }
        is Options.Ready -> {
            PickButton(
                value = current.values.firstOrNull { it.code == chosen }?.name,
                placeholder = stringResource(R.string.lostfound_handin_space_pick),
                enabled = enabled,
                onClick = { open = true },
            )
            if (open) {
                ModalBottomSheet(onDismissRequest = { open = false }) {
                    Column(modifier = Modifier.padding(start = 8.dp, end = 8.dp, bottom = 24.dp)) {
                        Choices(
                            title = stringResource(R.string.lostfound_handin_space_pick),
                            all = stringResource(R.string.lostfound_handin_space_none),
                            options = current,
                            name = { it.name },
                            code = { it.code },
                            chosen = chosen,
                            onChoose = { onChoose(it); open = false },
                            onRetry = {},
                        )
                    }
                }
            }
        }
    }
}

/** When it was found: a date no older than 30 days and not in the future, then the time, both by the campus clock. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun WhenButton(millis: Long, enabled: Boolean, onChange: (Long) -> Unit) {
    val zone = HandInForm.CAMPUS
    val current = Instant.ofEpochMilli(millis).atZone(zone)
    var step by rememberSaveable { mutableStateOf(0) }
    var pickedDate by rememberSaveable { mutableLongStateOf(0L) }
    val text = stringResource(
        R.string.lostfound_handin_when_value,
        foundOnText(current.toLocalDate().toString()),
        "%02d:%02d".format(current.hour, current.minute),
    )
    OutlinedButton(onClick = { step = 1 }, enabled = enabled, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(text, modifier = Modifier.weight(1f), textAlign = TextAlign.Start, color = MaterialTheme.colorScheme.onSurface)
    }
    if (step == 1) {
        val today = LocalDate.now(zone)
        val oldest = today.minusDays(HandInForm.LONGEST_AGO.toDays())
        val state = rememberDatePickerState(
            initialSelectedDateMillis = current.toLocalDate().atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean {
                    val day = Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate()
                    return !day.isBefore(oldest) && !day.isAfter(today)
                }
            },
        )
        DatePickerDialog(
            onDismissRequest = { step = 0 },
            confirmButton = {
                TextButton(
                    onClick = { pickedDate = state.selectedDateMillis ?: millis; step = 2 },
                    modifier = Modifier.heightIn(min = 48.dp),
                ) { Text(stringResource(R.string.lostfound_handin_ok)) }
            },
            dismissButton = {
                TextButton(onClick = { step = 0 }, modifier = Modifier.heightIn(min = 48.dp)) {
                    Text(stringResource(R.string.lostfound_handin_cancel))
                }
            },
        ) { DatePicker(state = state) }
    }
    if (step == 2) {
        val time = rememberTimePickerState(initialHour = current.hour, initialMinute = current.minute, is24Hour = true)
        AlertDialog(
            onDismissRequest = { step = 0 },
            title = { Text(stringResource(R.string.lostfound_handin_time_title)) },
            text = { TimePicker(state = time) },
            confirmButton = {
                TextButton(
                    onClick = {
                        val day = Instant.ofEpochMilli(pickedDate).atZone(ZoneOffset.UTC).toLocalDate()
                        onChange(LocalDateTime.of(day, LocalTime.of(time.hour, time.minute)).atZone(zone).toInstant().toEpochMilli())
                        step = 0
                    },
                    modifier = Modifier.heightIn(min = 48.dp),
                ) { Text(stringResource(R.string.lostfound_handin_ok)) }
            },
            dismissButton = {
                TextButton(onClick = { step = 0 }, modifier = Modifier.heightIn(min = 48.dp)) {
                    Text(stringResource(R.string.lostfound_handin_cancel))
                }
            },
        )
    }
}

@Composable
private fun waitText(seconds: Int): String =
    if (seconds >= 60) {
        val minutes = (seconds + 59) / 60
        pluralStringResource(R.plurals.lostfound_handin_wait_minutes, minutes, minutes)
    } else {
        pluralStringResource(R.plurals.lostfound_handin_wait_seconds, seconds, seconds)
    }

@Composable
private fun refusalText(problem: LostFoundProblem): String = when (problem) {
    LostFoundProblem.Offline -> stringResource(R.string.lostfound_handin_refusal_offline)
    LostFoundProblem.Unavailable -> stringResource(R.string.lostfound_handin_refusal_unavailable)
    is LostFoundProblem.Busy -> stringResource(R.string.lostfound_handin_refusal_busy, waitText(problem.retryAfterSeconds))
    is LostFoundProblem.Throttled -> stringResource(R.string.lostfound_handin_refusal_throttled)
    LostFoundProblem.Forbidden -> stringResource(R.string.lostfound_handin_refusal_forbidden)
    LostFoundProblem.SignedOut -> stringResource(R.string.lostfound_handin_refusal_signed_out)
    else -> stringResource(R.string.lostfound_handin_refusal_failed)
}

/** What the last send left: a refusal of the whole form, a check under way, or the wait of a `429`. */
@Composable
private fun Status(controller: HandInController, state: HandInState) {
    when {
        state == HandInState.Waiting -> {
            // Announced once with the wait as it first arrived; the seconds below change silently.
            val announced = stringResource(R.string.lostfound_handin_waiting, waitText(controller.announcedWait ?: controller.waitSeconds))
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    announced,
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                    fontSize = 14.sp,
                    lineHeight = 20.sp,
                    color = MaterialTheme.colorScheme.error,
                )
                val left = controller.waitSeconds
                Text(
                    stringResource(R.string.lostfound_handin_wait_left, "%d:%02d".format(left / 60, left % 60)),
                    modifier = Modifier.clearAndSetSemantics { },
                    style = MaterialTheme.typography.titleMedium,
                )
            }
        }
        else -> {
            val note = when (state) {
                HandInState.Checking -> stringResource(R.string.lostfound_handin_checking) to false
                HandInState.NotSent -> stringResource(R.string.lostfound_handin_not_sent) to true
                HandInState.Unsure -> stringResource(R.string.lostfound_handin_unsure) to false
                is HandInState.Editing -> state.problem?.let { refusalText(it) to true }
                else -> null
            }
            if (note != null) {
                Text(
                    note.first,
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                    fontSize = 14.sp,
                    lineHeight = 20.sp,
                    color = if (note.second) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun Actions(
    controller: HandInController,
    state: HandInState,
    busy: Boolean,
    locked: Boolean,
    onSend: () -> Unit,
    onSee: () -> Unit,
) {
    if (state == HandInState.Unsure) {
        Button(onClick = controller::recheck, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            Text(stringResource(R.string.lostfound_handin_recheck))
        }
        TextButton(onClick = onSee, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            Text(stringResource(R.string.lostfound_handin_see))
        }
        return
    }
    val label = when {
        busy -> R.string.lostfound_handin_sending
        state == HandInState.NotSent -> R.string.lostfound_handin_resend
        else -> R.string.lostfound_handin_send
    }
    Button(onClick = onSend, enabled = !locked, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(stringResource(label))
    }
}

@Composable
private fun Sent(onSee: () -> Unit, onClose: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxWidth().semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(stringResource(R.string.lostfound_handin_sent_title), style = MaterialTheme.typography.titleLarge)
        Text(
            stringResource(R.string.lostfound_handin_sent_body),
            fontSize = 14.sp,
            lineHeight = 20.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
    Button(onClick = onSee, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(stringResource(R.string.lostfound_handin_see))
    }
    TextButton(onClick = onClose, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(stringResource(R.string.lostfound_handin_close))
    }
}
