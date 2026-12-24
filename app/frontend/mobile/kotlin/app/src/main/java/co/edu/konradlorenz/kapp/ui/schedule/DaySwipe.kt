package co.edu.konradlorenz.kapp.ui.schedule

import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import co.edu.konradlorenz.kapp.R

/**
 * A horizontal swipe moves one day ([onSwipe] gets 1 for the next, -1 for the one before), and the
 * same two moves are actions for TalkBack, as for anyone who does not swipe: the strip and the
 * arrows do the same. The drag only starts once the finger has moved sideways past the touch slop,
 * so a vertical scroll of the axis is left alone, and it counts only past [Threshold].
 */
fun Modifier.daySwipe(onSwipe: (Int) -> Unit): Modifier = composed {
    val latest by rememberUpdatedState(onSwipe)
    val threshold = with(LocalDensity.current) { Threshold.toPx() }
    val next = stringResource(R.string.schedule_next_day)
    val previous = stringResource(R.string.schedule_previous_day)
    this
        .pointerInput(threshold) {
            var travelled = 0f
            detectHorizontalDragGestures(
                onDragStart = { travelled = 0f },
                onDragCancel = { travelled = 0f },
                onDragEnd = {
                    if (travelled <= -threshold) latest(1) else if (travelled >= threshold) latest(-1)
                    travelled = 0f
                },
            ) { _, amount -> travelled += amount }
        }
        .semantics {
            customActions = listOf(
                CustomAccessibilityAction(next) { latest(1); true },
                CustomAccessibilityAction(previous) { latest(-1); true },
            )
        }
}

private val Threshold = 64.dp
