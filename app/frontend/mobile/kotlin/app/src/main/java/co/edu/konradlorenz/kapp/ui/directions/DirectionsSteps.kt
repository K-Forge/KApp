package co.edu.konradlorenz.kapp.ui.directions

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.map.DirectionsOutcome
import co.edu.konradlorenz.kapp.data.map.lines

/**
 * The steps to a room (#301): how exactly the map knows it, the "Sin escaleras" switch and the steps in
 * order. Each outcome of the read is its own message; none is drawn as an empty list.
 */
@Composable
fun DirectionsSteps(
    outcome: DirectionsOutcome?,
    stepFree: Boolean,
    onStepFree: (Boolean) -> Unit,
    onRetry: () -> Unit,
    wingName: String?,
    modifier: Modifier = Modifier,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        StepFreeSwitch(stepFree, onStepFree)
        // The answer about stairs goes with the switch, in normal contrast: it is what a person who cannot climb reads first.
        (outcome as? DirectionsOutcome.Found)?.directions?.lines(stepFree, wingName)?.stepFree?.let {
            Text(it, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface, modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
        }
        when (outcome) {
            null -> Row(Modifier.fillMaxWidth().padding(24.dp), horizontalArrangement = Arrangement.Center) { CircularProgressIndicator() }
            is DirectionsOutcome.Found -> {
                val lines = outcome.directions.lines(stepFree, wingName)
                Card(
                    modifier = Modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite },
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                    elevation = CardDefaults.cardElevation(defaultElevation = 4.dp),
                ) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text(lines.precision, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
                        lines.steps.forEachIndexed { index, step -> Step(index + 1, step) }
                    }
                }
            }
            DirectionsOutcome.NotOnMap -> Message(R.string.directions_steps_not_on_map, null)
            DirectionsOutcome.Offline -> Message(R.string.directions_steps_offline, onRetry)
            DirectionsOutcome.Failed -> Message(R.string.directions_steps_failed, onRetry)
        }
    }
}

/** A row at least 48 dp tall that toggles as one control, so TalkBack reads the label with its state. */
@Composable
private fun StepFreeSwitch(on: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .toggleable(value = on, role = Role.Switch, onValueChange = onChange),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(stringResource(R.string.directions_step_free), Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
        Switch(checked = on, onCheckedChange = null)
    }
}

@Composable
private fun Step(number: Int, text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("$number.", Modifier.width(24.dp), fontWeight = FontWeight.Bold)
        Text(text, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
    }
}

@Composable
private fun Message(text: Int, onRetry: (() -> Unit)?) {
    Card(
        modifier = Modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite },
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
    ) {
        Column(Modifier.padding(16.dp)) {
            Text(stringResource(text), style = MaterialTheme.typography.bodyMedium)
            onRetry?.let { TextButton(onClick = it) { Text(stringResource(R.string.map_retry)) } }
        }
    }
}
