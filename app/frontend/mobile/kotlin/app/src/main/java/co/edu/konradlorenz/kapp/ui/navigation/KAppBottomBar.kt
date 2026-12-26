package co.edu.konradlorenz.kapp.ui.navigation

import android.content.Context
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import co.edu.konradlorenz.kapp.data.schedule.durationWords
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.sp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.ui.common.LocalGoHome
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.tones

private val BarHeight = 62.dp
private val BarBottomInset = 14.dp
private val BarShape = RoundedCornerShape(31.dp)
private val TabShape = RoundedCornerShape(22.dp)
private val TabSlot = 48.dp
private val ScrimFade = 36.dp

/** How far the content goes down before the bar folds, and how far back up before it opens. */
private val CollapseAfter = 16.dp
private val ExpandAfter = 8.dp

/**
 * What a screen has to leave free at its bottom so the bar does not cover its last row.
 *
 * The bar floats over the content rather than pushing it up, which is the whole point of the
 * shape: a card can scroll under it and still be reachable. It is short and close to the edge
 * (#494): at 320 dp a taller bar left room for half a card between it and the screen's edge.
 */
val BarContentPadding = BarHeight + BarBottomInset + 14.dp

/**
 * A screen with the floating bar over it.
 *
 * The bar is drawn after the content and inside the same box, so it sits on top of whatever
 * scrolls under it, and under it the background is painted from the bar's middle to the edge with a
 * short fade above, so nothing legible shows below it. Login and the invitation code are outside
 * this: they are not places the bar can take you.
 *
 * Scrolling down folds the bar into a circle with the active tab's icon, and a capsule beside it
 * offers [context]; scrolling up, or tapping the circle, opens it ([BarShrink]). With TalkBack or
 * any touch exploration on it never folds. [destinations] are the tabs the profile role sees
 * (destinationsFor), a list and not five fixed ones so the set can change without this changing. A
 * visitor has the map alone: no bar at all, and a crest that goes nowhere, since there is no Inicio (#232).
 */
@Composable
fun MainShell(
    current: KAppDestination,
    onSelect: (KAppDestination) -> Unit,
    modifier: Modifier = Modifier,
    destinations: List<KAppDestination> = KAppDestination.entries,
    context: BarContext? = null,
    onContext: (BarContext) -> Unit = {},
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    val exploring = rememberTouchExploration()
    val shrink = remember(current) {
        BarShrink(collapseAfter = with(density) { CollapseAfter.toPx() }, expandAfter = with(density) { ExpandAfter.toPx() })
    }
    shrink.enabled = !exploring
    var collapsed by remember(current) { mutableStateOf(false) }
    if (exploring && collapsed) collapsed = false
    val connection = remember(shrink) {
        object : NestedScrollConnection {
            override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
                // consumed.y < 0: the content went up, the finger too. Pulling down against the top is "at the top".
                val atTop = consumed.y == 0f && available.y > 0f
                shrink.scrolled(-consumed.y, atTop)
                if (collapsed != shrink.collapsed) collapsed = shrink.collapsed
                return Offset.Zero
            }
        }
    }
    Box(modifier = modifier.fillMaxSize()) {
        // The crest on every tab's band goes to Inicio (BrandBand).
        val goHome = if (KAppDestination.Home in destinations) {
            { onSelect(KAppDestination.Home) }
        } else {
            null
        }
        CompositionLocalProvider(LocalGoHome provides goHome) {
            Box(Modifier.fillMaxSize().nestedScroll(connection)) { content() }
        }
        if (destinations.size > 1) {
            KAppBottomBar(
                current = current,
                destinations = destinations,
                collapsed = collapsed,
                context = context,
                onSelect = onSelect,
                onContext = onContext,
                onOpen = {
                    shrink.open()
                    collapsed = false
                },
                modifier = Modifier.align(Alignment.BottomCenter),
            )
        }
    }
}

/** Whether TalkBack, or another service that explores by touch, is on; it changes while the app runs. */
@Composable
private fun rememberTouchExploration(): Boolean {
    val context = LocalContext.current
    val manager = remember { context.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager }
    var on by remember { mutableStateOf(manager.isTouchExplorationEnabled) }
    DisposableEffect(manager) {
        val listener = AccessibilityManager.TouchExplorationStateChangeListener { on = it }
        manager.addTouchExplorationStateChangeListener(listener)
        onDispose { manager.removeTouchExplorationStateChangeListener(listener) }
    }
    return on
}

/** "Remove animations" in the system settings: the animator duration scale is zero. */
@Composable
private fun rememberReducedMotion(): Boolean {
    val resolver = LocalContext.current.contentResolver
    return remember { Settings.Global.getFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
}

@Composable
private fun KAppBottomBar(
    current: KAppDestination,
    destinations: List<KAppDestination>,
    collapsed: Boolean,
    context: BarContext?,
    onSelect: (KAppDestination) -> Unit,
    onContext: (BarContext) -> Unit,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val reduced = rememberReducedMotion()
    val background = MaterialTheme.colorScheme.background
    Box(
        modifier = modifier
            .fillMaxWidth()
            // Nothing legible below the bar: clear above it, then the screen's own background to the edge (no blur: Android 10 has none).
            .drawBehind {
                val fade = ScrimFade.toPx()
                drawRect(
                    Brush.verticalGradient(listOf(Color.Transparent, background), startY = 0f, endY = fade),
                    size = Size(size.width, fade),
                )
                drawRect(background, topLeft = Offset(0f, fade), size = Size(size.width, size.height - fade))
            }
            .padding(top = ScrimFade)
            .navigationBarsPadding()
            .padding(start = 14.dp, end = 14.dp, bottom = BarBottomInset),
    ) {
        // One container: the capsule of tabs shrinks to the circle while the context comes in beside it, and stretches back.
        // No animation when the system has them off.
        BoxWithConstraints(Modifier.fillMaxWidth().heightIn(min = BarHeight)) {
            val full = maxWidth
            val width by animateDpAsState(if (collapsed) BarHeight else full, barSpec(reduced), label = "barWidth")
            val folded by animateFloatAsState(if (collapsed) 1f else 0f, barSpec(reduced), label = "barFolded")
            if (context != null && folded > 0f) {
                ContextCapsule(
                    context = context,
                    onClick = { onContext(context) },
                    enabled = collapsed,
                    modifier = Modifier
                        .padding(start = BarHeight + 10.dp)
                        .fillMaxWidth()
                        .graphicsLayer {
                            alpha = folded
                            translationY = (1f - folded) * 14.dp.toPx()
                        },
                )
            }
            val open = stringResource(R.string.bar_open)
            Box(
                modifier = Modifier
                    .width(width)
                    .height(BarHeight)
                    .then(surfaceModifier(BarShape)),
            ) {
                // The tabs keep their full width inside and are clipped by the shrinking capsule, so they do not reflow while it moves.
                // Not composed once folded: with a keyboard or a switch they would stay reachable without being seen.
                if (folded < 1f) {
                    Box(
                        modifier = Modifier
                            .wrapContentWidth(Alignment.Start, unbounded = true)
                            .requiredWidth(full)
                            .graphicsLayer { alpha = 1f - folded },
                    ) { OpenBar(current, destinations, onSelect, full) }
                }
                Icon(
                    painter = painterResource(current.icon),
                    contentDescription = null,
                    modifier = Modifier
                        .align(Alignment.Center)
                        .size(24.dp)
                        .graphicsLayer { alpha = folded },
                    tint = MaterialTheme.colorScheme.primary,
                )
                if (collapsed) {
                    // Over the tabs, so a tap on the circle opens the bar instead of landing on the tab under it.
                    Box(
                        Modifier
                            .matchParentSize()
                            .clickable(onClickLabel = open, role = Role.Button, onClick = onOpen)
                            .semantics { contentDescription = open },
                    )
                }
            }
        }
    }
}

private fun <T> barSpec(reduced: Boolean): androidx.compose.animation.core.AnimationSpec<T> =
    if (reduced) snap() else tween(300, easing = LinearOutSlowInEasing)

private val surfaceModifier: @Composable (androidx.compose.ui.graphics.Shape) -> Modifier = { shape ->
    Modifier
        .shadow(10.dp, shape, ambientColor = Brand, spotColor = Brand)
        .clip(shape)
        // Solid: nothing to read through it.
        .background(MaterialTheme.colorScheme.surface)
        .border(1.dp, tones.borderSoft, shape)
}

/** What a tab gives up so the active name is always drawn: how wide an inactive tab is, and how big the name is. */
internal data class TabSizing(val slot: Dp, val factor: Float)

private val ActiveTabExtra = 24.dp + 4.dp + 16.dp // the icon, the gap before the name, the pill's padding on both sides

/**
 * The active tab's name is never hidden (#496). The inactive tabs give way first, from [TabSlot] down to
 * 44 dp; only then does the name shrink, by [factor] of its size, to the point where it still fits whole.
 * [nameWidth] is the width of the name at a factor of its size.
 */
internal fun tabSizing(width: Dp, tabs: Int, nameWidth: (Float) -> Dp): TabSizing {
    fun room(slot: Dp) = width - 8.dp - slot * (tabs - 1)
    var slot = TabSlot
    while (slot >= MinTabSlot) {
        if (nameWidth(1f) + ActiveTabExtra <= room(slot)) return TabSizing(slot, 1f)
        slot -= 1.dp
    }
    var factor = 1f
    while (factor > MinNameFactor) {
        factor -= 0.05f
        if (nameWidth(factor) + ActiveTabExtra <= room(MinTabSlot)) return TabSizing(MinTabSlot, factor)
    }
    return TabSizing(MinTabSlot, MinNameFactor)
}

private val MinTabSlot = 44.dp
private const val MinNameFactor = 0.7f

/** Five icons; the active one always says its name, and the inactive ones give way for it. */
@Composable
private fun OpenBar(
    current: KAppDestination,
    destinations: List<KAppDestination>,
    onSelect: (KAppDestination) -> Unit,
    width: androidx.compose.ui.unit.Dp,
) {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val labelStyle = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold)
    val activeName = stringResource(current.label)
    val sizing = remember(width, destinations.size, activeName, labelStyle, density) {
        tabSizing(width, destinations.size) { factor ->
            val style = labelStyle.copy(fontSize = labelStyle.fontSize * factor)
            with(density) { measurer.measure(activeName, style, maxLines = 1, softWrap = false).size.width.toDp() }
        }
    }
    val shownStyle = labelStyle.copy(fontSize = labelStyle.fontSize * sizing.factor)
    Row(
        modifier = Modifier.width(width).padding(4.dp).heightIn(min = BarHeight - 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        destinations.forEach { destination ->
            val active = destination == current
            Tab(
                destination = destination,
                name = stringResource(destination.label),
                active = active,
                showName = active,
                labelStyle = shownStyle,
                modifier = if (active) Modifier.weight(1f) else Modifier.width(sizing.slot),
                onClick = { onSelect(destination) },
            )
        }
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.Tab(
    destination: KAppDestination,
    name: String,
    active: Boolean,
    showName: Boolean,
    labelStyle: androidx.compose.ui.text.TextStyle,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val colour = if (active) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
    Box(
        modifier = modifier
            .heightIn(min = TabSlot)
            .clip(TabShape)
            // selectable rather than clickable: a tab is one of a set, and this is what makes TalkBack say "tab, selected".
            // The name is always the full one, whether it is drawn or not.
            .semantics { contentDescription = name }
            .selectable(
                selected = active,
                interactionSource = null,
                indication = ripple(color = MaterialTheme.colorScheme.primary),
                role = Role.Tab,
                onClick = onClick,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier
                .clip(TabShape)
                .background(if (active) colour.copy(alpha = 0.14f) else Color.Transparent)
                .height(40.dp)
                .padding(horizontal = if (showName || active) 8.dp else 0.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(
                painter = painterResource(destination.icon),
                contentDescription = null,
                modifier = Modifier.size(24.dp),
                tint = colour,
            )
            if (showName) {
                Text(text = name, style = labelStyle, color = colour, maxLines = 1, softWrap = false)
            }
        }
    }
}

/** What the folded bar offers next to its circle: the class next or under way with "Cómo llegar", or a room to look for. */
@Composable
private fun ContextCapsule(context: BarContext, onClick: () -> Unit, enabled: Boolean, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(28.dp)
    val label = when (context) {
        is BarContext.Lesson -> stringResource(R.string.home_directions)
        BarContext.FindRoom -> stringResource(R.string.bar_find_room)
    }
    // TalkBack reads the whole of it, not the summary that fits: the full name, when and where, and what it does.
    val spoken = when (context) {
        is BarContext.Lesson -> "${context.course}. ${lessonLine(context)}. $label"
        BarContext.FindRoom -> label
    }
    // A summary of one line and one line, always the height of the circle and level with it; its text stops growing at 1.2x.
    val density = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(density.density, minOf(density.fontScale, 1.2f))) {
    Row(
        modifier = modifier
            .height(BarHeight)
            .then(surfaceModifier(shape))
            .clickable(enabled = enabled, onClickLabel = label, role = Role.Button, onClick = onClick)
            .clearAndSetSemantics { contentDescription = spoken }
            .padding(start = 18.dp, end = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        when (context) {
            is BarContext.Lesson -> {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = context.course,
                        fontSize = 13.sp,
                        lineHeight = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = lessonLine(context),
                        fontSize = 12.sp,
                        lineHeight = 15.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                // The action is the capsule itself ("Cómo llegar" is what it says to TalkBack); the arrow is its mark.
                Box(
                    modifier = Modifier.size(46.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        painter = painterResource(R.drawable.ic_pin),
                        contentDescription = null,
                        modifier = Modifier.size(22.dp),
                        tint = MaterialTheme.colorScheme.onPrimary,
                    )
                }
            }
            BarContext.FindRoom -> Text(
                text = label,
                modifier = Modifier.fillMaxWidth(),
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.primary,
            )
        }
    }
    }
}

@Composable
private fun lessonLine(lesson: BarContext.Lesson): String {
    // Whole hours and minutes, as the rest of the app says them: 1 h 59 min is not "en 1 hora".
    val when_ = lesson.startsInMinutes?.let { stringResource(R.string.bar_in, durationWords(maxOf(it, 1))) }
        ?: stringResource(R.string.bar_now)
    val where = lesson.room?.let { co.edu.konradlorenz.kapp.ui.common.roomText(it, lesson.roomName, null) }
    return where?.let { "$when_ · $it" } ?: when_
}
