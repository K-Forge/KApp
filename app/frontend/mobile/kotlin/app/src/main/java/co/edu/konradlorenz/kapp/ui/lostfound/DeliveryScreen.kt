package co.edu.konradlorenz.kapp.ui.lostfound

import android.app.Activity
import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.lostfound.MyClaim
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import kotlinx.coroutines.delay

/**
 * The delivery code (#379). It is a secret for as long as it shows: the window is `FLAG_SECURE`
 * (no screenshot, no recents thumbnail), the code is in no log, saved state or clipboard, it is
 * dropped when it expires, when the screen is left and when the app goes to the background.
 */
@Composable
internal fun DeliveryScreen(claim: MyClaim, delivery: DeliveryController, onClose: () -> Unit) {
    val context = LocalContext.current
    DisposableEffect(Unit) {
        val window = (context as? Activity)?.window
        window?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        val owner = context as? LifecycleOwner
        val observer = object : DefaultLifecycleObserver {
            override fun onStop(owner: LifecycleOwner) = delivery.clear()
        }
        owner?.lifecycle?.addObserver(observer)
        onDispose {
            owner?.lifecycle?.removeObserver(observer)
            delivery.clear()
            window?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }
    BackHandler(onBack = onClose)
    // One tick a second, to count and to drop the code the moment it ends.
    LaunchedEffect(delivery.state) {
        while (delivery.state is DeliveryState.Shown) {
            delivery.tick()
            delay(1000)
        }
    }
    val back = stringResource(R.string.lostfound_back)
    Column(modifier = Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        BrandBand(
            title = stringResource(R.string.lostfound_delivery_title),
            leading = {
                TextButton(onClick = onClose, modifier = Modifier.semantics { contentDescription = back }) {
                    Text("‹", fontSize = 26.sp, color = Color.White)
                }
            },
        )
        val refused = delivery.state as? DeliveryState.Refused
        // A refusal is a whole-screen message that scrolls by itself: it cannot sit inside this scroll.
        if (refused != null) {
            Problem(refused.problem, onRetry = { delivery.request(claim.id) })
            return@Column
        }
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = ScreenPadding, vertical = 20.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(claim.item.categoryName, style = MaterialTheme.typography.titleMedium)
            when (val state = delivery.state) {
                DeliveryState.Idle -> Idle(onAsk = { delivery.request(claim.id) })
                DeliveryState.Requesting -> Text(
                    stringResource(R.string.lostfound_delivery_asking),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                is DeliveryState.Shown -> Shown(state, delivery.seconds)
                DeliveryState.Expired -> Expired(onAsk = { delivery.request(claim.id) })
                DeliveryState.NotConfirmed -> NotConfirmed(onClose)
                is DeliveryState.Refused -> Unit
            }
        }
    }
}

@Composable
private fun Idle(onAsk: () -> Unit) {
    Text(
        stringResource(R.string.lostfound_delivery_idle_body),
        textAlign = TextAlign.Center,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Button(onClick = onAsk, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(stringResource(R.string.lostfound_delivery_ask))
    }
}

@Composable
private fun Shown(state: DeliveryState.Shown, seconds: Long) {
    val code = state.issued.code
    // Eight characters, read as two groups of four: "6BTH 4WNC". Always on one line, so Reception reads it
    // in one go; with a large font the size is lowered so the line still fits instead of wrapping or cutting.
    val shownCode = code.take(4) + " " + code.drop(4)
    val large = LocalConfiguration.current.fontScale > 1.3f
    // TalkBack reads each character, not a word that is not one.
    val spoken = stringResource(R.string.lostfound_delivery_code_description, code.toList().joinToString(", "))
    Text(
        stringResource(R.string.lostfound_delivery_show),
        textAlign = TextAlign.Center,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(MaterialTheme.colorScheme.surface)
            .padding(vertical = 22.dp, horizontal = 12.dp)
            // One announcement, character by character; the text inside is not read again as a word.
            .clearAndSetSemantics { contentDescription = spoken },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        val style = MaterialTheme.typography.displaySmall.copy(
            fontFamily = FontFamily.Monospace,
            fontWeight = FontWeight.Bold,
            letterSpacing = if (large) 1.sp else 2.sp,
            // Brand purple nearly vanishes on the dark card; the text colour reads in both themes.
            color = MaterialTheme.colorScheme.onSurface,
        )
        Text(
            shownCode,
            style = if (large) style.copy(fontSize = 28.sp) else style,
            maxLines = 1,
            softWrap = false,
        )
    }
    // The minute count is the only thing TalkBack reads: a second-by-second change would be read all the time.
    val minutes = ((seconds + 59) / 60).toInt()
    val leftDescription = pluralStringResource(R.plurals.lostfound_delivery_left_description, minutes, minutes)
    Text(
        text = stringResource(R.string.lostfound_delivery_left, "%d:%02d".format(seconds / 60, seconds % 60)),
        modifier = Modifier.semantics {
            contentDescription = leftDescription
        },
        style = MaterialTheme.typography.titleMedium,
        color = MaterialTheme.colorScheme.onSurface,
    )
    Text(
        stringResource(R.string.lostfound_delivery_once),
        textAlign = TextAlign.Center,
        fontSize = 13.sp,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

@Composable
private fun Expired(onAsk: () -> Unit) {
    Text(stringResource(R.string.lostfound_delivery_expired_title), style = MaterialTheme.typography.titleMedium)
    Text(
        stringResource(R.string.lostfound_delivery_expired_body),
        textAlign = TextAlign.Center,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Button(onClick = onAsk, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(stringResource(R.string.lostfound_delivery_ask_again))
    }
}

@Composable
private fun NotConfirmed(onClose: () -> Unit) {
    Text(stringResource(R.string.lostfound_delivery_not_confirmed_title), style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
    Text(
        stringResource(R.string.lostfound_delivery_not_confirmed_body),
        textAlign = TextAlign.Center,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Button(onClick = onClose, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(stringResource(R.string.lostfound_delivery_back))
    }
}
