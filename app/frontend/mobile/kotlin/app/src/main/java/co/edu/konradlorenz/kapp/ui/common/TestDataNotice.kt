package co.edu.konradlorenz.kapp.ui.common

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.ui.theme.InProgress
import co.edu.konradlorenz.kapp.ui.theme.tones

/**
 * The notice that what a screen shows is test data (`source: TEST`, issue #44).
 *
 * It is never hidden, but it takes one line: "Datos de prueba" with an arrow, and the full text opens
 * under it when it is tapped. At 320 dp the whole text took a sixth of the screen on every visit (#494).
 * The open state is not saved: the next visit starts with the line again.
 */
@Composable
fun TestDataNotice(text: String, modifier: Modifier = Modifier) {
    var open by remember { mutableStateOf(false) }
    val opened = stringResource(R.string.test_notice_opened)
    val closed = stringResource(R.string.test_notice_closed)
    Column(
        modifier = modifier
            .padding(top = 12.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(InProgress.copy(alpha = 0.35f))
            .clickable(role = Role.Button) { open = !open }
            .semantics { stateDescription = if (open) opened else closed }
            .padding(horizontal = 12.dp),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                text = stringResource(R.string.test_notice_title),
                fontSize = 13.sp,
                lineHeight = 18.sp,
                fontWeight = FontWeight.SemiBold,
                color = tones.onLime,
            )
            Text(text = if (open) "▴" else "▾", fontSize = 13.sp, color = tones.onLime)
        }
        if (open) {
            Text(
                text = text,
                modifier = Modifier.padding(bottom = 12.dp),
                fontSize = 13.sp,
                lineHeight = 18.sp,
                color = tones.onLime,
            )
        }
    }
}
