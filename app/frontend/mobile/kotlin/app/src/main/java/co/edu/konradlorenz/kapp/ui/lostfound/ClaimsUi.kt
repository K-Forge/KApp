package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.SheetValue
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.lostfound.ClaimState
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.MyClaim
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
import co.edu.konradlorenz.kapp.data.lostfound.foundOnText
import co.edu.konradlorenz.kapp.data.lostfound.text
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.toned

private val CardShape = RoundedCornerShape(16.dp)

/** Buscar, Mis reclamos and Entregados: three choices, one chosen, each a target of at least 48 dp. */
@Composable
internal fun Tabs(selected: Int, onSelect: (Int) -> Unit) {
    val labels = listOf(
        stringResource(R.string.lostfound_tab_search),
        stringResource(R.string.lostfound_tab_claims),
        stringResource(R.string.lostfound_tab_handed),
    )
    Row(
        modifier = Modifier
            .fillMaxWidth()
            // With a large font one label wraps: all three take the height of the tallest.
            .height(IntrinsicSize.Min)
            .padding(horizontal = ScreenPadding, vertical = 10.dp)
            .selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        labels.forEachIndexed { index, label ->
            val on = index == selected
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (on) Brand else MaterialTheme.colorScheme.surface)
                    .border(1.dp, if (on) Brand else MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(14.dp))
                    .selectable(selected = on, role = Role.Tab, onClick = { onSelect(index) }),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = label,
                    modifier = Modifier.padding(horizontal = 2.dp, vertical = 6.dp),
                    textAlign = TextAlign.Center,
                    fontWeight = FontWeight.SemiBold,
                    // Three labels share one row: at 1.5x a longer size breaks "Entregados" in the middle of the word.
                    fontSize = 13.sp,
                    color = if (on) androidx.compose.ui.graphics.Color.White else MaterialTheme.colorScheme.onSurface,
                )
            }
        }
    }
}

/** The claim form for one object, as a sheet. The text is the screen's; the controller keeps none of it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ClaimSheet(item: PublicItem, form: ClaimController, onClose: (seeClaims: Boolean) -> Unit) {
    var text by rememberSaveable { mutableStateOf("") }
    val state = form.state
    // While a send or its check runs the person must see how it ends: the sheet does not close,
    // or they could open it again and spend the second of the two claims an object allows.
    val busy = state == ClaimFormState.Sending || state == ClaimFormState.Checking
    val typed = text.isNotBlank() && (state is ClaimFormState.Editing || state == ClaimFormState.NotSent)
    var asking by rememberSaveable { mutableStateOf(false) }
    val finished = state is ClaimFormState.Sent || state is ClaimFormState.Unsure || state is ClaimFormState.AlreadyClaimed
    val busyNow by rememberUpdatedState(busy)
    val typedNow by rememberUpdatedState(typed)
    val requestClose = {
        when {
            busy -> Unit
            typed -> asking = true
            else -> onClose(finished)
        }
    }
    val sheet = rememberModalBottomSheetState(
        skipPartiallyExpanded = true,
        confirmValueChange = { target ->
            if (target != SheetValue.Hidden) {
                true
            } else {
                if (!busyNow && typedNow) asking = true
                !busyNow && !typedNow
            }
        },
    )
    if (asking) {
        AlertDialog(
            onDismissRequest = { asking = false },
            title = { Text(stringResource(R.string.lostfound_claim_discard_title)) },
            text = { Text(stringResource(R.string.lostfound_claim_discard_body)) },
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
    ModalBottomSheet(
        onDismissRequest = requestClose,
        sheetState = sheet,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 16.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(stringResource(R.string.lostfound_claim_title), style = MaterialTheme.typography.titleLarge)
            Column {
                Text(item.categoryName, style = MaterialTheme.typography.titleSmall)
                Text(item.place.text(), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(
                    stringResource(R.string.lostfound_found_on, foundOnText(item.foundOn)),
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            when (state) {
                ClaimFormState.Sent -> Outcome(
                    title = stringResource(R.string.lostfound_claim_sent_title),
                    body = stringResource(R.string.lostfound_claim_sent_body),
                    action = stringResource(R.string.lostfound_claim_see_mine),
                    onAction = { onClose(true) },
                )
                ClaimFormState.AlreadyClaimed -> Outcome(
                    title = null,
                    body = stringResource(R.string.lostfound_claim_already),
                    action = stringResource(R.string.lostfound_claim_see_mine),
                    onAction = { onClose(true) },
                )
                ClaimFormState.Unsure -> Outcome(
                    title = null,
                    body = stringResource(R.string.lostfound_claim_unsure),
                    action = stringResource(R.string.lostfound_claim_see_mine),
                    onAction = { onClose(true) },
                )
                else -> Form(text, { text = it; form.edit() }, state, onSend = { form.send(text) })
            }
        }
    }
}

@Composable
private fun Outcome(title: String?, body: String, action: String, onAction: () -> Unit) {
    Column(
        modifier = Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (title != null) Text(title, style = MaterialTheme.typography.titleMedium)
        Text(body, fontSize = 14.sp, lineHeight = 20.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    Button(onClick = onAction, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text(action) }
}

@Composable
private fun Form(text: String, onText: (String) -> Unit, state: ClaimFormState, onSend: () -> Unit) {
    Text(
        stringResource(R.string.lostfound_claim_hint),
        fontSize = 13.sp,
        lineHeight = 18.sp,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    val editing = state as? ClaimFormState.Editing
    val busy = state == ClaimFormState.Sending || state == ClaimFormState.Checking
    val length = text.trim().length
    val message = when {
        editing?.tooShort == true ->
            stringResource(R.string.lostfound_claim_too_short, ClaimController.MIN, length)
        editing?.tooLong == true -> stringResource(R.string.lostfound_claim_too_long, ClaimController.MAX)
        editing?.problem != null -> claimProblemText(editing.problem)
        state == ClaimFormState.Checking -> stringResource(R.string.lostfound_claim_checking)
        state == ClaimFormState.NotSent -> stringResource(R.string.lostfound_claim_not_sent)
        else -> null
    }
    OutlinedTextField(
        value = text,
        onValueChange = onText,
        enabled = !busy,
        modifier = Modifier.fillMaxWidth().heightIn(min = 140.dp),
        label = { Text(stringResource(R.string.lostfound_claim_field)) },
        isError = editing?.tooShort == true || editing?.tooLong == true,
        supportingText = {
            Text(stringResource(R.string.lostfound_claim_counter, length, ClaimController.MAX))
        },
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
    )
    if (message != null) {
        Text(
            text = message,
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            fontSize = 14.sp,
            lineHeight = 20.sp,
            color = if (state == ClaimFormState.Checking) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.error,
        )
    }
    val label = when {
        state == ClaimFormState.Sending || state == ClaimFormState.Checking -> R.string.lostfound_claim_sending
        state == ClaimFormState.NotSent -> R.string.lostfound_claim_resend
        else -> R.string.lostfound_claim_send
    }
    Button(
        onClick = onSend,
        enabled = !busy,
        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
    ) { Text(stringResource(label)) }
}

/** A refusal said as it is: one message for a 409, whatever its cause. */
@Composable
private fun claimProblemText(problem: LostFoundProblem): String = when (problem) {
    LostFoundProblem.Conflict -> stringResource(R.string.lostfound_claim_conflict)
    LostFoundProblem.NotFound -> stringResource(R.string.lostfound_claim_not_found)
    is LostFoundProblem.Busy ->
        pluralStringResource(R.plurals.lostfound_claim_busy, problem.retryAfterSeconds, problem.retryAfterSeconds)
    LostFoundProblem.Forbidden -> stringResource(R.string.lostfound_claim_forbidden)
    LostFoundProblem.SignedOut -> stringResource(R.string.lostfound_claim_signed_out)
    is LostFoundProblem.Invalid -> problem.message ?: stringResource(R.string.lostfound_claim_invalid)
    else -> stringResource(R.string.lostfound_claim_failed)
}

/** Mis reclamos. A list it could not read is a message, never "no claims". */
@Composable
internal fun MyClaims(claims: MyClaimsController, onAtDesk: (MyClaim) -> Unit) {
    var retiring by rememberSaveable { mutableStateOf<String?>(null) }
    when (val list = claims.list) {
        ClaimListState.Loading -> Loading(stringResource(R.string.lostfound_claims_loading))
        is ClaimListState.Failed -> Problem(list.problem, onRetry = claims::retry)
        is ClaimListState.Loaded -> if (list.unreadable) {
            // Not knowing is not "no claims": say why and offer to read again.
            Problem(list.staleProblem ?: LostFoundProblem.Failed, onRetry = claims::retry)
        } else if (list.claims.isEmpty()) {
            Notice(
                stringResource(R.string.lostfound_claims_empty_title),
                stringResource(R.string.lostfound_claims_empty_body),
                null,
                {},
            )
        } else {
            ClaimList(claims, list, onRetire = { retiring = it }, onAtDesk = onAtDesk)
        }
    }
    val target = (claims.list as? ClaimListState.Loaded)?.claims?.firstOrNull { it.id == retiring }
    if (target != null) {
        RetireDialog(
            claim = target,
            onConfirm = { claims.retire(target.id); retiring = null },
            onDismiss = { retiring = null },
        )
    }
}

@Composable
private fun ClaimList(claims: MyClaimsController, list: ClaimListState.Loaded, onRetire: (String) -> Unit, onAtDesk: (MyClaim) -> Unit) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(
            start = ScreenPadding, end = ScreenPadding, top = 4.dp,
            bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding(),
        ),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        val note = claims.cancelNote
        if (note != null) {
            item { Banner(retireNoteText(note.problem), onDismiss = claims::dismissNote) }
        }
        if (list.staleProblem != null) {
            item { Banner(stringResource(R.string.lostfound_claims_stale), actionLabel = stringResource(R.string.lostfound_retry), onAction = claims::retry) }
        }
        items(list.claims, key = { it.id }) { claim ->
            ClaimRow(claim, working = claim.id in claims.retiring, onRetire = { onRetire(claim.id) }, onAtDesk = { onAtDesk(claim) })
        }
        item {
            when {
                list.loadingMore -> Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                    val reading = stringResource(R.string.lostfound_more_loading)
                    androidx.compose.material3.CircularProgressIndicator(
                        Modifier.semantics { contentDescription = reading; liveRegion = LiveRegionMode.Polite },
                    )
                }
                list.moreProblem != null -> Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
                    Text(
                        stringResource(R.string.lostfound_claims_more_failed),
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                        fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    MoreButton(claims::loadMore)
                }
                list.nextCursor != null -> Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { MoreButton(claims::loadMore) }
            }
        }
    }
}

@Composable
internal fun Banner(text: String, actionLabel: String? = null, onAction: () -> Unit = {}, onDismiss: (() -> Unit)? = null) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(MaterialTheme.colorScheme.errorContainer)
            .padding(12.dp)
            .semantics { liveRegion = LiveRegionMode.Polite },
    ) {
        Text(text, fontSize = 14.sp, lineHeight = 20.sp, color = MaterialTheme.colorScheme.onErrorContainer)
        if (actionLabel != null) {
            TextButton(onClick = onAction, modifier = Modifier.heightIn(min = 48.dp)) { Text(actionLabel, fontWeight = FontWeight.SemiBold) }
        }
        if (onDismiss != null) {
            TextButton(onClick = onDismiss, modifier = Modifier.heightIn(min = 48.dp)) {
                Text(stringResource(R.string.lostfound_note_dismiss), fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun retireNoteText(problem: LostFoundProblem): String = when {
    problem == LostFoundProblem.Conflict -> stringResource(R.string.lostfound_retire_note_conflict)
    problem.outcomeUnknown -> stringResource(R.string.lostfound_retire_note_unsure)
    else -> stringResource(R.string.lostfound_retire_note_failed)
}

@Composable
private fun stateLabel(state: ClaimState) = stringResource(
    when (state) {
        ClaimState.Pending -> R.string.lostfound_claim_state_pending
        ClaimState.Confirmed -> R.string.lostfound_claim_state_confirmed
        ClaimState.Rejected -> R.string.lostfound_claim_state_rejected
        ClaimState.Cancelled -> R.string.lostfound_claim_state_cancelled
        ClaimState.Completed -> R.string.lostfound_claim_state_completed
        ClaimState.Unknown -> R.string.lostfound_claim_state_unknown
    },
)

/**
 * One claim: the object, where it is, and the state in words. A rejected claim shows its state and
 * nothing more: the API sends no reason, and nobody sees another person's anything.
 */
@Composable
private fun ClaimRow(claim: MyClaim, working: Boolean, onRetire: () -> Unit, onAtDesk: () -> Unit) {
    val state = claim.state
    val place = claim.item.place.text()
    val day = foundOnText(claim.item.foundOn)
    val label = stateLabel(state)
    val note = when (state) {
        ClaimState.Pending -> stringResource(R.string.lostfound_claim_note_pending)
        ClaimState.Confirmed -> stringResource(R.string.lostfound_claim_note_confirmed)
        else -> null
    }
    val description = stringResource(R.string.lostfound_claim_row_description, claim.item.categoryName, label, place, day)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Column(modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = description }) {
            Row(horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                Text(claim.item.categoryName, style = MaterialTheme.typography.titleSmall, modifier = Modifier.weight(1f))
                Text(label, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Brand.toned())
            }
            Text(
                "$place · " + stringResource(R.string.lostfound_found_on, day),
                fontSize = 13.sp,
                lineHeight = 18.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            if (note != null) Text(note, fontSize = 13.sp, lineHeight = 18.sp, color = MaterialTheme.colorScheme.onSurface)
        }
        // Only a confirmed claim may ask for the code.
        if (state == ClaimState.Confirmed) {
            Button(onClick = onAtDesk, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
                Text(stringResource(R.string.lostfound_at_desk))
            }
        }
        if (state.open) {
            OutlinedButton(
                onClick = onRetire,
                enabled = !working,
                modifier = Modifier.heightIn(min = 48.dp),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = MaterialTheme.colorScheme.primary),
            ) {
                Text(stringResource(if (working) R.string.lostfound_retiring else R.string.lostfound_retire))
            }
        }
    }
}

/** What retiring means depends on the state: a confirmed claim may already have a code, which stops working. */
@Composable
private fun RetireDialog(claim: MyClaim, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.lostfound_retire_title, claim.item.categoryName)) },
        text = {
            Text(
                stringResource(
                    if (claim.state == ClaimState.Confirmed) R.string.lostfound_retire_body_confirmed
                    else R.string.lostfound_retire_body_pending,
                ),
            )
        },
        confirmButton = {
            TextButton(onClick = onConfirm, modifier = Modifier.heightIn(min = 48.dp)) {
                Text(stringResource(R.string.lostfound_retire), fontWeight = FontWeight.SemiBold)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss, modifier = Modifier.heightIn(min = 48.dp)) {
                Text(stringResource(R.string.lostfound_retire_keep))
            }
        },
    )
}
