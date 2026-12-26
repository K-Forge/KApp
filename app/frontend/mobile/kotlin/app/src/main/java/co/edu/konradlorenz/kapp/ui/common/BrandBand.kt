package co.edu.konradlorenz.kapp.ui.common

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.ui.theme.Brand

// Read off the band of docs/design/mobile/HomeAndroid.dc.html, which is drawn on a 360x800 canvas.
// The pixels there are dp here.

/** The side margin every screen inside the bar uses. */
val ScreenPadding = 16.dp

/** The band below the status bar. The 24 dp a card climbs back into it is the caller's business. */
val BandContentHeight = 80.dp

/**
 * What the crest on the band does: go to Inicio. MainShell provides it, so the five tabs get it
 * without passing it down; a screen outside the tabs, like Invitación, has none and its crest is
 * only a picture.
 */
val LocalGoHome = staticCompositionLocalOf<(() -> Unit)?> { null }

/** How far the first card of a screen climbs back into the band. */
val BandOverlap = 24.dp

/** The band of a screen that is all content, like the semáforo's canvas: just the row, no card to climb into it. */
val CompactBandHeight = 52.dp

/**
 * The purple band at the top of every screen behind the bottom bar.
 *
 * Inicio draws it with the greeting and the student's initials; the other four have only their
 * name to put in it. It runs to the very top of the display and the system paints the status bar
 * over it, which is why MainActivity forces white status icons: they are always on purple.
 *
 * A screen draws it twice. First behind everything, full height, so its first card can climb
 * [BandOverlap] into it. Then once more as a [cover], last, over the scrolling content. At rest
 * the cover leaves those last 24 dp to the card; as the content scrolls it grows by as much as
 * the content moved ([scrolled], from [coverScrolled]), so nothing slides over the purple and
 * whatever scrolls up goes under the band instead of over it.
 */
@Composable
fun BrandBand(
    title: String,
    cover: Boolean = false,
    scrolled: Dp = 0.dp,
    compact: Boolean = false,
    leading: @Composable (() -> Unit)? = null,
    trailing: @Composable (() -> Unit)? = null,
) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(Brand)
            .statusBarsPadding()
            .height(
                when {
                    compact -> CompactBandHeight
                    cover -> BandContentHeight - (BandOverlap - scrolled).coerceAtLeast(0.dp)
                    else -> BandContentHeight
                },
            )
            .padding(horizontal = ScreenPadding),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(44.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Before the crest: where Android puts the way back, on a screen that has one.
            leading?.invoke()
            val goHome = LocalGoHome.current
            val goHomeLabel = stringResource(R.string.band_go_home)
            Box(
                modifier = Modifier
                    .size(40.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(Color.White)
                    .then(
                        if (goHome != null) {
                            Modifier.clickable(onClickLabel = goHomeLabel, onClick = goHome)
                        } else {
                            Modifier
                        },
                    ),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    painter = painterResource(R.drawable.konrad_logo),
                    contentDescription = stringResource(R.string.app_logo_description),
                    modifier = Modifier.size(30.dp),
                    // The crest keeps its own colours.
                    tint = Color.Unspecified,
                )
            }
            BandTitle(title, Modifier.weight(1f))
            trailing?.invoke()
        }
    }
}

/**
 * How far a screen's content has scrolled, up to [BandOverlap]: what [BrandBand]'s cover grows by.
 * [scrollPx] is read inside a derived state, so the screen recomposes only while that first
 * stretch is being scrolled, not on every frame of a long list.
 */
@Composable
fun coverScrolled(scrollPx: () -> Int): Dp {
    val density = LocalDensity.current
    val overlapPx = with(density) { BandOverlap.roundToPx() }
    val used by remember(overlapPx) { derivedStateOf { scrollPx().coerceIn(0, overlapPx) } }
    return with(density) { used.toDp() }
}


private val BandTitleSizes = listOf(26.sp, 24.sp, 22.sp, 20.sp, 18.sp)
private val BandTitleTwoLines = listOf(16.sp, 14.sp, 12.sp)

/**
 * The title of the band, never cut. It starts at 26 sp on one line and shrinks a step at a time until it
 * fits; at 18 sp it goes to two lines of 16 sp, shrinking to 12 sp for a word that still does not fit, which the band's row holds. There is no ellipsis:
 * a name is not something to abbreviate, and at 320 dp with a 1.3 font "Hola, Estudiante" lost its last half.
 */
@Composable
private fun BandTitle(title: String, modifier: Modifier = Modifier) {
    var step by remember(title, LocalDensity.current.fontScale) { mutableIntStateOf(0) }
    val twoLines = step >= BandTitleSizes.size
    val size = if (twoLines) BandTitleTwoLines[(step - BandTitleSizes.size).coerceAtMost(BandTitleTwoLines.lastIndex)] else BandTitleSizes[step]
    Text(
        text = title,
        modifier = modifier,
        fontSize = size,
        lineHeight = (size.value * if (twoLines) 1.15f else 1.23f).sp,
        fontWeight = FontWeight.Bold,
        letterSpacing = (-0.4).sp,
        color = Color.White,
        maxLines = if (twoLines) 2 else 1,
        softWrap = twoLines,
        onTextLayout = { layout ->
            // A word broken in two is as bad as one cut off: the first line must end at a space.
            val brokenWord = twoLines && layout.lineCount > 1 && layout.getLineEnd(0).let { it in 1 until title.length && !title[it - 1].isWhitespace() }
            if ((layout.hasVisualOverflow || brokenWord) && step < BandTitleSizes.size + BandTitleTwoLines.lastIndex) step += 1
        },
    )
}
