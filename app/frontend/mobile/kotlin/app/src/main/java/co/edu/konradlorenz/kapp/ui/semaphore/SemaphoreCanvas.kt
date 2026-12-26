package co.edu.konradlorenz.kapp.ui.semaphore

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.animateDecay
import androidx.compose.animation.splineBasedDecay
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateCentroid
import androidx.compose.foundation.gestures.calculateCentroidSize
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.semaphore.CanvasGeometry
import co.edu.konradlorenz.kapp.data.semaphore.CanvasLink
import co.edu.konradlorenz.kapp.data.semaphore.CourseStatus
import co.edu.konradlorenz.kapp.data.semaphore.PrerequisiteGraph
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreData
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreItem
import co.edu.konradlorenz.kapp.data.semaphore.canvasLinks
import co.edu.konradlorenz.kapp.data.semaphore.layoutLanes
import co.edu.konradlorenz.kapp.data.semaphore.semesterTaken
import co.edu.konradlorenz.kapp.data.semaphore.studentPeriod
import co.edu.konradlorenz.kapp.ui.theme.ErrorRed
import co.edu.konradlorenz.kapp.ui.theme.SemesterColors
import co.edu.konradlorenz.kapp.ui.theme.romanSemester
import co.edu.konradlorenz.kapp.ui.theme.tones
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlin.math.abs

/** What colours the boxes of the canvas: the semester each is taken in, or its status. */
enum class CanvasColouring { Semester, Status }

private val BoxShape = RoundedCornerShape(6.dp)
private val HeadingHeight = 56.dp
private val ZoomBarHeight = 52.dp
private val MinTouch = 48.dp

/** The controls sit above the fade the bar paints over the content, so they are never half faded. */
private val ControlsLift = 24.dp

/** What the card of a tapped course takes above the bar and the zoom controls, with its margin. */
private val CardReserve = 190.dp

/**
 * The semáforo as a canvas (#311): the pensum's semesters as columns that never move, chains as
 * rows, lines between a course and what it asks for. It is laid out once. A drag, a pinch, a
 * double tap or a fling only changes [CanvasViewport], which the one layer holding every box and
 * line reads when it draws, so nothing is measured again on a frame.
 */
@Composable
fun SemaphoreCanvas(
    data: SemaphoreData,
    items: List<SemaphoreItem>,
    selected: String?,
    colouring: CanvasColouring,
    onSelect: (String?) -> Unit,
    onOpen: (SemaphoreItem) -> Unit,
    modifier: Modifier = Modifier,
    bottomInset: Dp = 0.dp,
    warnings: List<CanvasLink> = emptyList(),
    memory: CanvasMemory? = null,
    onMemory: (CanvasMemory) -> Unit = {},
    barLeading: @Composable () -> Unit = {},
    bottomContent: @Composable ColumnScope.() -> Unit = {},
    showCard: Boolean = true,
) {
    val dark = tones.dark
    val pensum = data.pensum
    val geometry = remember { CanvasGeometry() }
    val layout = remember(pensum) { layoutLanes(pensum) }
    val links = remember(pensum) { canvasLinks(pensum) }
    val graph = remember(pensum) { PrerequisiteGraph(pensum.courses) }
    val levels = remember(pensum) { pensum.courses.associate { it.pensumItemCode to it.level } }
    val itemOf = remember(items) { items.associateBy { it.course.pensumItemCode } }
    val period = remember(data) { studentPeriod(pensum, data.semaphore) }
    val semesters = remember(items, period) { semesterTaken(items, period) }
    val boxes = remember(pensum, layout) {
        pensum.courses.map {
            val row = layout.rows.getValue(it.pensumItemCode)
            CanvasBox(it.pensumItemCode, geometry.left(it.level), geometry.top(row), geometry.boxWidth, geometry.boxHeight)
        }
    }
    val contentWidth = geometry.width(pensum.levels)
    val contentHeight = geometry.height(layout)
    val hot = remember(selected, graph) { selected?.let { graph.chain(it) } }

    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val slop = LocalViewConfiguration.current.touchSlop
    var size by remember { mutableStateOf(IntSize.Zero) }
    // What the controls (and, planning, the palette) take above the bar. The canvas can be moved until its
    // last row is clear of them (CanvasViewport.clamped), also on a short view.
    var controlsHeight by remember { mutableStateOf(0) }
    val navigationBottom = WindowInsets.navigationBars.getBottom(density).toFloat()
    val frame = remember(size, contentWidth, contentHeight, density, bottomInset, controlsHeight, navigationBottom) {
        CanvasViewport.Frame(
            viewWidth = size.width.toFloat(), viewHeight = size.height.toFloat(),
            contentWidth = contentWidth, contentHeight = contentHeight, density = density.density,
            topInset = with(density) { (HeadingHeight + 8.dp).toPx() },
            bottomInset = with(density) { (bottomInset + ControlsLift + 8.dp).toPx() } + navigationBottom + maxOf(controlsHeight.toFloat(), with(density) { ZoomBarHeight.toPx() }),
        )
    }
    val current by rememberUpdatedState(frame)
    // The tap handler lives as long as the screen: it must call what the screen says now, not what it said then.
    val select by rememberUpdatedState(onSelect)
    val currentLeft = geometry.left(period.current.coerceIn(1, pensum.levels))
    // One state for the life of the screen, so the gestures and `far` never hold an old one. It
    // opens on the student's own semester, at a size where names read, once the view has a size.
    var viewport by remember { mutableStateOf(CanvasViewport(1f, 0f, 0f)) }
    // Turning the phone, or coming back from the list, keeps the point that was at the centre.
    var lastFrame by remember { mutableStateOf<CanvasViewport.Frame?>(null) }
    val remembered by rememberUpdatedState(memory)
    LaunchedEffect(pensum, size) {
        if (size == IntSize.Zero) return@LaunchedEffect
        val before = lastFrame
        val keep = if (before != null && before.viewWidth > 0f) viewport.memory(before) else remembered
        viewport = if (keep != null) CanvasViewport.restore(frame, keep) else CanvasViewport.opening(frame, currentLeft, geometry.boxWidth)
        lastFrame = frame
    }
    DisposableEffect(Unit) {
        onDispose { if (lastFrame != null) onMemory(viewport.memory(current)) }
    }
    // A tapped course must not end up under its own card: bring it into what is left free.
    val reserve = with(density) { CardReserve.toPx() }
    LaunchedEffect(selected) {
        val box = boxes.firstOrNull { it.code == selected } ?: return@LaunchedEffect
        val from = viewport
        val to = from.revealed(current, box, current.bottomInset + reserve)
        if (to != from) {
            animate(0f, 1f, animationSpec = tween(220)) { t, _ ->
                viewport = CanvasViewport(from.zoom, from.offsetX + (to.offsetX - from.offsetX) * t, from.offsetY + (to.offsetY - from.offsetY) * t)
            }
        }
    }
    val far by remember { derivedStateOf { viewport.isFar() } }
    var fling by remember { mutableStateOf<Job?>(null) }
    val minTouch = with(density) { MinTouch.toPx() }
    val canvasLabel = stringResource(R.string.semaphore_view_canvas)

    Box(
        modifier
            .fillMaxSize()
            .onSizeChanged { size = it }
            .clipToBounds()
            .semantics { contentDescription = canvasLabel }
            .pointerInput(Unit) {
                detectTapGestures(
                    onTap = { at -> select(viewport.boxAt(current, boxes, at.x, at.y, minTouch)?.code) },
                    onDoubleTap = { at -> viewport = viewport.doubleTapped(current, at.x, at.y) },
                )
            }
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    fling?.cancel()
                    val tracker = FlingTracker()
                    var moved = false
                    var panMotion = 0f
                    var zoomMotion = 0f
                    var fingers: Int
                    var lifted: Long
                    do {
                        val event = awaitPointerEvent()
                        val cancelled = event.changes.any { it.isConsumed }
                        fingers = event.changes.count { it.pressed }
                        lifted = event.changes.maxOf { it.uptimeMillis }
                        if (!cancelled) {
                            val zoom = event.calculateZoom()
                            val pan = event.calculatePan()
                            val centroid = event.calculateCentroid(useCurrent = false)
                            if (!moved) {
                                zoomMotion += abs(1 - zoom) * event.calculateCentroidSize(useCurrent = false)
                                panMotion += pan.getDistance()
                                if (zoomMotion > slop || panMotion > slop) moved = true
                            }
                            // Every sample counts, the ones before the slop too: a short flick is over
                            // soon after it starts moving.
                            tracker.add(
                                event.changes.first().uptimeMillis,
                                event.changes.filter { it.pressed }.map { it.position.x to it.position.y },
                            )
                            if (moved) {
                                if (centroid != Offset.Unspecified) {
                                    viewport = viewport.zoomed(current, zoom, centroid.x, centroid.y).panned(current, pan.x, pan.y)
                                }
                                event.changes.forEach { if (it.positionChanged()) it.consume() }
                            }
                        }
                    } while (!cancelled && event.changes.any { it.pressed })
                    if (moved && fingers == 0) {
                        // A pinch that ends has no velocity: only one finger, moving, throws it.
                        val v = tracker.finish(lifted) ?: return@awaitEachGesture
                        fling = scope.launch {
                            var last = Offset.Zero
                            Animatable(Offset.Zero, Offset.VectorConverter).animateDecay(
                                Offset(v.first, v.second), splineBasedDecay<Offset>(density),
                            ) {
                                viewport = viewport.panned(current, value.x - last.x, value.y - last.y)
                                last = value
                            }
                        }
                    }
                }
            },
    ) {
        // The canvas is geometry: its text keeps one size and zoom is how it is read larger.
        CompositionLocalProvider(LocalDensity provides Density(density.density, fontScale = 1f)) {
            Box(
                Modifier
                    .wrapContentSize(Alignment.TopStart, unbounded = true)
                    .requiredSize(contentWidth.dp, contentHeight.dp)
                    .graphicsLayer {
                        transformOrigin = TransformOrigin(0f, 0f)
                        scaleX = viewport.zoom
                        scaleY = viewport.zoom
                        translationX = viewport.offsetX
                        translationY = viewport.offsetY
                    },
            ) {
                Links(links, layout.rows, geometry, levels, hot, warnings, contentWidth, contentHeight)
                pensum.courses.forEach { course ->
                    val item = itemOf[course.pensumItemCode] ?: return@forEach
                    CourseBox(
                        item = item,
                        semester = semesters[course.pensumItemCode],
                        colouring = colouring,
                        dark = dark,
                        far = far,
                        dim = hot != null && course.pensumItemCode !in hot,
                        selected = selected == course.pensumItemCode,
                        modifier = Modifier.offset(
                            geometry.left(course.level).dp,
                            geometry.top(layout.rows.getValue(course.pensumItemCode)).dp,
                        ),
                    )
                }
            }
            Headings(data, geometry, dark, far, { viewport }, frame)
        }
        val chosen = selected?.let(itemOf::get)
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(start = 12.dp, end = 12.dp, bottom = bottomInset + ControlsLift),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Column(
                Modifier.onSizeChanged { controlsHeight = it.height },
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
            bottomContent()
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            barLeading()
            ZoomBar(
                onIn = { viewport = viewport.zoomed(current, CanvasViewport.BUTTON_ZOOM, current.viewWidth / 2, current.viewHeight / 2) },
                onOut = { viewport = viewport.zoomed(current, 1 / CanvasViewport.BUTTON_ZOOM, current.viewWidth / 2, current.viewHeight / 2) },
                onAll = {
                    viewport = if (viewport.isOverview(current)) {
                        CanvasViewport.opening(current, currentLeft, geometry.boxWidth)
                    } else {
                        CanvasViewport.fitAll(current)
                    }
                },
            )
            }
            }
            if (chosen != null && showCard) {
                ChainCard(
                    item = chosen,
                    semester = semesters[chosen.course.pensumItemCode],
                    requires = graph.requires(chosen.course.pensumItemCode).mapNotNull { itemOf[it]?.displayName },
                    opens = graph.opens(chosen.course.pensumItemCode),
                    onOpen = { onOpen(chosen) },
                    onClose = { onSelect(null) },
                )
            }
        }
    }
}

/** The lines: one path per prerequisite, elbows in the gap before the column of the course. */
@Composable
private fun Links(
    links: List<CanvasLink>,
    rows: Map<String, Float>,
    geometry: CanvasGeometry,
    levels: Map<String, Int>,
    hot: Set<String>?,
    warnings: List<CanvasLink>,
    width: Float,
    height: Float,
) {
    val warned = warnings.toSet()
    val colour = if (tones.dark) Color.White else Color(0xFF3B3142)
    Box(
        Modifier
            .requiredSize(width.dp, height.dp)
            .drawBehind {
                val stroke = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
                links.forEach { link ->
                    val a = levels[link.from] ?: return@forEach
                    val b = levels[link.to] ?: return@forEach
                    val points = geometry.elbow(a, rows.getValue(link.from), b, rows.getValue(link.to))
                    val on = hot == null || (link.from in hot && link.to in hot)
                    val path = Path().apply {
                        points.forEachIndexed { i, p ->
                            if (i == 0) moveTo(p.x.dp.toPx(), p.y.dp.toPx()) else lineTo(p.x.dp.toPx(), p.y.dp.toPx())
                        }
                    }
                    if (link in warned) return@forEach
                    drawPath(path, colour.copy(alpha = if (on) 0.85f else 0.12f), style = stroke)
                }
                // A line left in the wrong order: solid, red and thicker, with a mark on it, so it
                // is told apart by shape as well as colour. Never dashed.
                val bad = Stroke(5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
                warned.forEach { link ->
                    val a = levels[link.from] ?: return@forEach
                    val b = levels[link.to] ?: return@forEach
                    val points = geometry.elbow(a, rows.getValue(link.from), b, rows.getValue(link.to))
                    val path = Path().apply {
                        points.forEachIndexed { i, p ->
                            if (i == 0) moveTo(p.x.dp.toPx(), p.y.dp.toPx()) else lineTo(p.x.dp.toPx(), p.y.dp.toPx())
                        }
                    }
                    drawPath(path, ErrorRed, style = bad)
                    val mid = points[(points.size - 1) / 2].let { p -> points[points.size / 2].let { q -> Offset((p.x + q.x) / 2f, (p.y + q.y) / 2f) } }
                    drawWarningMark(Offset(mid.x.dp.toPx(), mid.y.dp.toPx()), 11.dp.toPx())
                }
            },
    )
}

/** A triangle with an exclamation mark, centred on [at]: the mark a line out of order carries. */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawWarningMark(at: Offset, r: Float) {
    val triangle = Path().apply {
        moveTo(at.x, at.y - r)
        lineTo(at.x + r * 1.1f, at.y + r * 0.8f)
        lineTo(at.x - r * 1.1f, at.y + r * 0.8f)
        close()
    }
    drawPath(triangle, Color.White, style = Stroke(r * 0.5f, join = StrokeJoin.Round))
    drawPath(triangle, ErrorRed)
    drawLine(Color.White, Offset(at.x, at.y - r * 0.35f), Offset(at.x, at.y + r * 0.2f), strokeWidth = r * 0.28f, cap = StrokeCap.Round)
    drawCircle(Color.White, r * 0.15f, Offset(at.x, at.y + r * 0.5f))
}

/** One course: its colour, a ring when it is being taken, its semester in the corner. */
@Composable
private fun CourseBox(
    item: SemaphoreItem,
    semester: Int?,
    colouring: CanvasColouring,
    dark: Boolean,
    far: Boolean,
    dim: Boolean,
    selected: Boolean,
    modifier: Modifier = Modifier,
) {
    val scheme = MaterialTheme.colorScheme
    val status = item.status
    val bySemester = colouring == CanvasColouring.Semester
    val sem = SemesterColors.of(semester, dark)
    val (statusFill, statusText) = coloursOf(status)
    val taken = status == CourseStatus.Passed || status == CourseStatus.InProgress
    // Filled is passed, a ring is in progress, outline only is still ahead, red is failed.
    val fill: Color
    val text: Color
    val edge: Color
    when {
        status == CourseStatus.Failed -> { fill = ErrorRed; text = Color.White; edge = ErrorRed }
        !taken -> { fill = scheme.surface; text = scheme.onSurface; edge = if (bySemester) sem.fill else scheme.outline }
        bySemester -> { fill = sem.fill; text = sem.onFill; edge = sem.fill }
        else -> { fill = statusFill; text = statusText; edge = statusFill }
    }
    val ring = if (status == CourseStatus.InProgress) edge else Color.Transparent
    val action = scheme.primary
    Box(modifier.requiredSize(148.dp, 58.dp).alpha(if (dim) 0.16f else 1f)) {
        Box(
            Modifier
                .matchParentSize()
                .drawBehind {
                    if (ring != Color.Transparent) {
                        drawRoundRect(
                            ring, Offset(-6.dp.toPx(), -6.dp.toPx()),
                            Size(size.width + 12.dp.toPx(), size.height + 12.dp.toPx()),
                            CornerRadius(10.dp.toPx()), style = Stroke(3.dp.toPx()),
                        )
                    }
                    if (selected) {
                        drawRoundRect(
                            action, Offset(-8.dp.toPx(), -8.dp.toPx()),
                            Size(size.width + 16.dp.toPx(), size.height + 16.dp.toPx()),
                            CornerRadius(12.dp.toPx()), style = Stroke(4.dp.toPx()),
                        )
                    }
                }
                .background(fill, BoxShape)
                .border(3.dp, edge, BoxShape)
                .padding(horizontal = 7.dp, vertical = 3.dp),
            contentAlignment = Alignment.Center,
        ) {
            if (!far) {
                Text(
                    text = "${item.displayName} (${item.course.credits})",
                    color = text,
                    fontSize = 12.sp,
                    lineHeight = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    textAlign = TextAlign.Center,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (semester != null) {
            Text(
                text = romanSemester(semester),
                color = sem.onFill,
                fontSize = 11.sp,
                lineHeight = 14.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                softWrap = false,
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .offset(x = 12.dp, y = (-12).dp)
                    .background(sem.fill, RoundedCornerShape(10.dp))
                    .border(1.dp, scheme.background, RoundedCornerShape(10.dp))
                    .padding(horizontal = 6.dp, vertical = 2.dp),
            )
        }
    }
}

/** The semesters' names and credits, fixed at the top while the canvas moves under them. */
@Composable
private fun Headings(
    data: SemaphoreData,
    geometry: CanvasGeometry,
    dark: Boolean,
    far: Boolean,
    viewport: () -> CanvasViewport,
    frame: CanvasViewport.Frame,
) {
    val scheme = MaterialTheme.colorScheme
    Box(
        Modifier
            .fillMaxWidth()
            .height(HeadingHeight + 16.dp)
            .background(Brush.verticalGradient(listOf(scheme.background, scheme.background, Color.Transparent))),
    ) {
        (1..data.pensum.levels).forEach { level ->
            val credits = data.pensum.courses.filter { it.level == level }.sumOf { it.credits }
            val colour = SemesterColors.of(level, dark)
            Column(
                Modifier
                    .align(Alignment.TopStart)
                    .widthIn(min = 96.dp)
                    .graphicsLayer {
                        // Centred over its column, wherever the canvas is.
                        translationX = viewport().screenX(frame, geometry.left(level) + geometry.boxWidth / 2) - size.width / 2f
                    }
                    .padding(top = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    text = romanSemester(level),
                    color = colour.onFill,
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                    modifier = Modifier.background(colour.fill, RoundedCornerShape(8.dp)).padding(horizontal = 10.dp, vertical = 2.dp),
                )
                if (!far) {
                    Text(
                        text = stringResource(R.string.semaphore_credits, credits),
                        fontSize = 12.sp,
                        color = scheme.onSurfaceVariant,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}

@Composable
internal fun ZoomBar(onIn: () -> Unit, onOut: () -> Unit, onAll: () -> Unit, modifier: Modifier = Modifier) {
    val zoomOut = stringResource(R.string.semaphore_zoom_out)
    val zoomIn = stringResource(R.string.semaphore_zoom_in)
    Row(
        modifier
            .background(MaterialTheme.colorScheme.surface, RoundedCornerShape(26.dp))
            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(26.dp))
            .padding(3.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TextButton(
            onClick = onOut,
            modifier = Modifier.size(48.dp).semantics { contentDescription = zoomOut },
            contentPadding = PaddingValues(0.dp),
        ) { Text("−", fontSize = 22.sp, fontWeight = FontWeight.Bold) }
        TextButton(onClick = onAll, modifier = Modifier.height(48.dp)) {
            Text(stringResource(R.string.semaphore_fit_all), fontWeight = FontWeight.SemiBold)
        }
        TextButton(
            onClick = onIn,
            modifier = Modifier.size(48.dp).semantics { contentDescription = zoomIn },
            contentPadding = PaddingValues(0.dp),
        ) { Text("+", fontSize = 22.sp, fontWeight = FontWeight.Bold) }
    }
}

/** What a tapped course says, low on the screen so the canvas stays visible above it. */
@Composable
private fun ChainCard(
    item: SemaphoreItem,
    semester: Int?,
    requires: List<String>,
    opens: Int,
    onOpen: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val scheme = MaterialTheme.colorScheme
    Column(
        modifier
            .fillMaxWidth()
            .widthIn(max = 460.dp)
            .background(scheme.surface, RoundedCornerShape(20.dp))
            .border(1.dp, scheme.outlineVariant, RoundedCornerShape(20.dp))
            .padding(start = 16.dp, top = 12.dp, end = 8.dp, bottom = 4.dp),
    ) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f)) {
                Text(item.displayName, style = MaterialTheme.typography.titleMedium, color = scheme.onSurface, maxLines = 2, overflow = TextOverflow.Ellipsis)
                val status = stringResource(statusLabel(item.status))
                val line = if (semester != null) {
                    stringResource(R.string.semaphore_card_status_semester, status, item.course.credits, romanSemester(semester))
                } else {
                    stringResource(R.string.semaphore_card_status, status, item.course.credits)
                }
                Text(line, fontSize = 13.sp, color = scheme.onSurfaceVariant)
            }
            val close = stringResource(R.string.semaphore_cancel)
            TextButton(
                onClick = onClose,
                modifier = Modifier.size(48.dp).semantics { contentDescription = close },
                contentPadding = PaddingValues(0.dp),
            ) { Text("×", fontSize = 22.sp) }
        }
        Text(
            text = if (requires.isEmpty()) stringResource(R.string.semaphore_card_requires_none)
            else stringResource(R.string.semaphore_card_requires, requires.joinToString(", ")),
            fontSize = 13.sp,
            color = scheme.onSurface,
            modifier = Modifier.padding(top = 4.dp),
        )
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = if (opens == 0) stringResource(R.string.semaphore_card_opens_none)
                else pluralStringResource(R.plurals.semaphore_card_opens, opens, opens),
                fontWeight = FontWeight.Bold,
                fontSize = 14.sp,
                color = scheme.onSurface,
                modifier = Modifier.weight(1f),
            )
            TextButton(onClick = onOpen) { Text(stringResource(R.string.semaphore_card_details), fontWeight = FontWeight.SemiBold) }
        }
    }
}

private fun statusLabel(status: CourseStatus): Int = when (status) {
    CourseStatus.Passed -> R.string.semaphore_status_passed
    CourseStatus.InProgress -> R.string.semaphore_status_in_progress
    CourseStatus.Eligible -> R.string.semaphore_status_eligible
    CourseStatus.Blocked -> R.string.semaphore_status_blocked
    CourseStatus.Failed -> R.string.semaphore_status_failed
    CourseStatus.Postponed -> R.string.semaphore_status_postponed
    CourseStatus.Other -> R.string.semaphore_status_other
}
