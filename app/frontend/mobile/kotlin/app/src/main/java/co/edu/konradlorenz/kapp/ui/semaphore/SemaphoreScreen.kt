package co.edu.konradlorenz.kapp.ui.semaphore

import androidx.annotation.StringRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Button
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import co.edu.konradlorenz.kapp.data.semaphore.OrderNotice
import co.edu.konradlorenz.kapp.data.semaphore.WriteResult
import co.edu.konradlorenz.kapp.data.semaphore.canvasLinks
import co.edu.konradlorenz.kapp.data.semaphore.orderWarnings
import co.edu.konradlorenz.kapp.data.semaphore.semesterOfLevel
import co.edu.konradlorenz.kapp.ui.common.TestDataNotice
import co.edu.konradlorenz.kapp.ui.common.CompactBandHeight
import co.edu.konradlorenz.kapp.ui.theme.SemesterColors
import co.edu.konradlorenz.kapp.ui.theme.romanSemester
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.AssistChipDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.Density
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import android.content.Context
import android.view.accessibility.AccessibilityManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.semaphore.AcademicPlan
import co.edu.konradlorenz.kapp.data.semaphore.CourseStatus
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreData
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreItem
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreLevel
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreState
import co.edu.konradlorenz.kapp.data.semaphore.allowedLevels
import co.edu.konradlorenz.kapp.data.semaphore.studentPeriod
import co.edu.konradlorenz.kapp.data.semaphore.buildSemaphore
import co.edu.konradlorenz.kapp.data.semaphore.formatGrade
import co.edu.konradlorenz.kapp.data.semaphore.formatHours
import co.edu.konradlorenz.kapp.data.semaphore.formatPeriod
import co.edu.konradlorenz.kapp.data.semaphore.plannableLevels
import co.edu.konradlorenz.kapp.ui.common.BandContentHeight
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.common.coverScrolled
import co.edu.konradlorenz.kapp.ui.common.hexColor
import co.edu.konradlorenz.kapp.ui.navigation.BarContentPadding
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.ErrorRed
import co.edu.konradlorenz.kapp.ui.theme.InProgress
import co.edu.konradlorenz.kapp.ui.theme.OnPostponed
import co.edu.konradlorenz.kapp.ui.theme.Passed
import co.edu.konradlorenz.kapp.ui.theme.Pending
import co.edu.konradlorenz.kapp.ui.theme.Postponed
import co.edu.konradlorenz.kapp.ui.theme.TextSoft
import co.edu.konradlorenz.kapp.ui.theme.tones
import co.edu.konradlorenz.kapp.ui.theme.toned
import kotlin.math.roundToInt

private val CardShape = RoundedCornerShape(18.dp)
private val ItemShape = RoundedCornerShape(12.dp)

/**
 * Semáforo (issue #44), from docs/api/semaphore.openapi.yaml 2.0.0.
 *
 * No mockup covers it. On a phone the pensum's grid - levels across, areas down - would be nine
 * columns of unreadable tiles, so it is drawn one semester under the other: each item a row painted
 * by its status, with its area's colour on its edge. Tapping one opens what SINU says about it and,
 * with a plan open, where the student means to take it.
 *
 * Read-only by contract: no status and no grade is ever asked for. The plans are the one thing
 * written, and the grid switches between the pensum as published and any plan.
 */
@Composable
fun SemaphoreScreen(viewModel: SemaphoreViewModel = viewModel(factory = SemaphoreViewModel.Factory)) {
    val state by viewModel.state.collectAsState()

    val scroll = rememberScrollState()
    val context = LocalContext.current
    val largeText = LocalDensity.current.fontScale >= LargeTextScale
    val screenReader = remember(context) {
        (context.getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager)?.isTouchExplorationEnabled == true
    }
    // The canvas is for a finger. A screen reader or large text get the list, which they read best.
    val view = viewModel.view ?: if (screenReader || largeText) SemaphoreView.List else SemaphoreView.Canvas
    val ready = state as? SemaphoreState.Ready
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        val onCanvas = ready != null && view == SemaphoreView.Canvas
        BrandBand(title = stringResource(R.string.home_shortcut_semaphore), compact = onCanvas)

        if (ready != null && onCanvas) {
            CanvasMode(ready.data, viewModel)
            return@Box
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .padding(top = BandContentHeight - 24.dp)
                .verticalScroll(scroll)
                .padding(start = ScreenPadding, end = ScreenPadding, bottom = BarContentPadding)
                .navigationBarsPadding(),
        ) {
            when (val current = state) {
                SemaphoreState.Loading -> Card {
                    CircularProgressIndicator(
                        modifier = Modifier
                            .align(Alignment.CenterHorizontally)
                            .padding(vertical = 32.dp),
                        color = Brand.toned(),
                    )
                }
                SemaphoreState.NoProgram -> Card { Message(R.string.semaphore_no_program) }
                SemaphoreState.Failed -> Card {
                    Message(R.string.semaphore_failed)
                    TextButton(
                        onClick = viewModel::retry,
                        modifier = Modifier.align(Alignment.CenterHorizontally),
                    ) { Text(stringResource(R.string.semaphore_retry)) }
                }
                is SemaphoreState.Ready -> Ready(current.data, viewModel)
            }
        }
        // Over the content, so what scrolls up goes under the title (BrandBand).
        BrandBand(
            title = stringResource(R.string.home_shortcut_semaphore),
            cover = true,
            scrolled = coverScrolled { scroll.value },
        )
    }
}

@Composable
private fun Ready(data: SemaphoreData, viewModel: SemaphoreViewModel) {
    val plan = viewModel.planOf(data)
    val levels = remember(data, plan) {
        buildSemaphore(data.pensum, data.semaphore, data.eligible, plan)
    }

    Summary(data)
    if (data.semaphore.source == "TEST") TestNotice()
    ViewSwitch(view = SemaphoreView.List, viewModel = viewModel, modifier = Modifier.padding(top = 12.dp))
    PlanBar(data, plan, viewModel)
    if (viewModel.saveFailed && viewModel.openItem == null) SaveFailed()
    Legend()
    // A level with nothing in it says nothing: a pensum fills every level, so an empty one is a
    // plan that moved everything out of it, and the sheet is where things are moved back.
    levels.filter { it.items.isNotEmpty() }.forEach { level ->
        LevelSection(level, current = level.level == data.semaphore.currentLevel, onOpen = viewModel::open)
    }
    // In a plan, the level after the furthest one used is always there, empty until a course is
    // moved to it: where the courses left for later go (issue #176).
    if (plan != null) {
        val extra = plannableLevels(data.pensum.levels, plan).last
        val lastUsed = levels.lastOrNull { it.items.isNotEmpty() }?.level ?: 0
        if (extra > lastUsed) ExtraLevel(extra)
    }

    val open = levels.flatMap { it.items }.firstOrNull { it.course.pensumItemCode == viewModel.openItem }
    if (open != null) {
        ItemSheet(item = open, data = data, plan = plan, viewModel = viewModel)
    }
    if (viewModel.naming) {
        NamePlanDialog(onCreate = viewModel::createPlan, onDismiss = viewModel::stopNaming)
    }
    DeletePlanDialog(viewModel)
}

/** Below this, text is large enough that the list reads better than the canvas. */
private const val LargeTextScale = 1.3f

/** The canvas: it does not scroll, since moving over it is what the finger does. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun CanvasMode(data: SemaphoreData, viewModel: SemaphoreViewModel) {
    val plan = viewModel.planOf(data)
    val levels = remember(data, plan) { buildSemaphore(data.pensum, data.semaphore, data.eligible, plan) }
    val items = remember(levels) { levels.flatMap { it.items } }
    val period = remember(data) { studentPeriod(data.pensum, data.semaphore) }
    val links = remember(data) { canvasLinks(data.pensum) }
    val warnings = remember(items, links, period) { orderWarnings(items, links, period) }
    val dark = tones.dark
    val palette = remember(items, period, plan, data) {
        val range = plannableLevels(data.pensum.levels, plan)
        (maxOf(period.next, range.first)..range.last).map { level ->
            PaletteEntry(
                level = level,
                semester = semesterOfLevel(items, period, level),
                credits = items.filter { it.level == level }.sumOf { it.course.credits },
            )
        }
    }
    val pen = palette.firstOrNull { it.level == viewModel.pen }?.level ?: palette.firstOrNull()?.level
    val planning = viewModel.planning && plan != null
    val defaultName = stringResource(R.string.semaphore_plan_default_name)
    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .padding(top = CompactBandHeight + 4.dp),
    ) {
        // One flow: what no longer fits goes to the next line instead of being cut. The labels of these controls stop
        // growing at 1.0x: at 1.3x on 320 dp they took four rows of the top and left no canvas (#494).
        val density = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides Density(density.density, minOf(density.fontScale, 1.0f))) {
            FlowRow(
                Modifier.fillMaxWidth().padding(horizontal = ScreenPadding),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(0.dp),
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                ViewSwitch(SemaphoreView.Canvas, viewModel)
                val bySemester = viewModel.colouring == CanvasColouring.Semester
                val colourSaid = stringResource(if (bySemester) R.string.semaphore_color_by_semester else R.string.semaphore_color_by_status)
                AssistChip(
                    onClick = viewModel::toggleColouring,
                    modifier = Modifier.semantics { contentDescription = colourSaid },
                    label = {
                        Text(
                            stringResource(if (bySemester) R.string.semaphore_by_semester else R.string.semaphore_by_status),
                            maxLines = 1,
                        )
                    },
                )
                PlanMenu(data, plan, viewModel)
                if (planning) {
                    TextButton(onClick = { plan?.let(viewModel::undoLast) }, enabled = viewModel.undo.isNotEmpty()) {
                        Text(stringResource(R.string.semaphore_undo), fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        }
        SemaphoreCanvas(
            data = data,
            items = items,
            selected = viewModel.selected,
            colouring = viewModel.colouring,
            onSelect = { code ->
                if (!planning) {
                    viewModel.select(code)
                } else if (code != null && pen != null && plan != null) {
                    viewModel.paint(plan, code, pen)
                }
            },
            onOpen = viewModel::open,
            modifier = Modifier.weight(1f),
            bottomInset = BarContentPadding,
            warnings = warnings,
            memory = viewModel.canvasMemory,
            onMemory = { viewModel.canvasMemory = it },
            showCard = !planning,
            barLeading = {
                if (planning) {
                    Button(onClick = viewModel::stopPlanning, modifier = Modifier.heightIn(min = 48.dp)) {
                        Text(stringResource(R.string.semaphore_plan_done))
                    }
                } else {
                    Button(
                        onClick = { viewModel.startPlanning(data, defaultName) },
                        enabled = !viewModel.saving,
                        modifier = Modifier.heightIn(min = 48.dp),
                    ) { Text(stringResource(R.string.semaphore_plan_mode), fontWeight = FontWeight.SemiBold) }
                }
            },
            bottomContent = {
                val note = viewModel.notice
                if (note != null) NoticeCard(noticeText(note), onClose = viewModel::dismissNotice)
                if (planning && pen != null) {
                    if (note == null) {
                        Text(
                            stringResource(R.string.semaphore_plan_hint_paint),
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier
                                .background(MaterialTheme.colorScheme.surface, RoundedCornerShape(12.dp))
                                .padding(horizontal = 12.dp, vertical = 6.dp),
                        )
                    }
                    Palette(palette, pen, dark, onPick = viewModel::choosePen)
                }
            },
        )
    }
    items.firstOrNull { it.course.pensumItemCode == viewModel.openItem }?.let {
        ItemSheet(item = it, data = data, plan = plan, viewModel = viewModel)
    }
    if (viewModel.naming) NamePlanDialog(onCreate = viewModel::createPlan, onDismiss = viewModel::stopNaming)
    DeletePlanDialog(viewModel)
}

/** A semester the palette offers: its pensum level, the number it is for the student, its credits. */
private data class PaletteEntry(val level: Int, val semester: Int?, val credits: Int)

/** The semesters to paint with, within thumb reach: each with the credits it holds right now. */
@Composable
private fun Palette(entries: List<PaletteEntry>, pen: Int, dark: Boolean, onPick: (Int) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        entries.forEach { entry ->
            val colour = SemesterColors.of(entry.semester, dark)
            val chosen = entry.level == pen
            val name = entry.semester?.let(::romanSemester) ?: "–"
            val description = stringResource(R.string.semaphore_palette_item, name, entry.credits)
            Column(
                Modifier
                    .widthIn(min = 64.dp)
                    .heightIn(min = 56.dp)
                    .background(colour.fill, RoundedCornerShape(14.dp))
                    .border(if (chosen) 4.dp else 1.dp, if (chosen) scheme.primary else scheme.outlineVariant, RoundedCornerShape(14.dp))
                    .clickable(onClickLabel = description) { onPick(entry.level) }
                    .semantics { contentDescription = description; selected = chosen }
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Text(name, color = colour.onFill, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                Text(stringResource(R.string.semaphore_palette_credits, entry.credits), color = colour.onFill, fontSize = 12.sp)
            }
        }
    }
}

@Composable
private fun NoticeCard(text: String, onClose: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier
            .fillMaxWidth()
            .background(scheme.surface, RoundedCornerShape(16.dp))
            .border(1.dp, scheme.outlineVariant, RoundedCornerShape(16.dp))
            .padding(start = 14.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text, fontSize = 14.sp, lineHeight = 19.sp, color = scheme.onSurface, modifier = Modifier.weight(1f))
        val close = stringResource(R.string.semaphore_cancel)
        TextButton(
            onClick = onClose,
            modifier = Modifier.size(48.dp).semantics { contentDescription = close },
            contentPadding = PaddingValues(0.dp),
        ) { Text("×", fontSize = 22.sp) }
    }
}

/** What Planear says after a tap, in plain words. */
@Composable
private fun noticeText(notice: PlanNotice): String = when (notice) {
    is PlanNotice.Refused -> stringResource(
        if (notice.status == CourseStatus.Failed) R.string.semaphore_notice_failed else R.string.semaphore_notice_taken,
    )
    is PlanNotice.Order -> when (val n = notice.notice) {
        is OrderNotice.GoesFirst -> stringResource(R.string.semaphore_notice_goes_first, n.first.displayName)
        is OrderNotice.TooEarly -> stringResource(R.string.semaphore_notice_too_early, n.dependent.displayName)
    }
    PlanNotice.PlansNotRead -> stringResource(R.string.semaphore_notice_plans_not_read)
    is PlanNotice.PlanCreated -> stringResource(R.string.semaphore_notice_plan_created, notice.name)
    is PlanNotice.NotSaved -> when (notice.result) {
        WriteResult.Refused -> stringResource(R.string.semaphore_notice_refused)
        WriteResult.Offline -> stringResource(R.string.semaphore_notice_offline)
        else -> stringResource(R.string.semaphore_save_failed)
    }
}

/** Canvas or list: one control with two positions. */
@Composable
private fun ViewSwitch(view: SemaphoreView, viewModel: SemaphoreViewModel, modifier: Modifier = Modifier) {
    val options = listOf(SemaphoreView.Canvas to R.string.semaphore_view_canvas, SemaphoreView.List to R.string.semaphore_view_list)
    SingleChoiceSegmentedButtonRow(modifier) {
        options.forEachIndexed { index, (each, label) ->
            SegmentedButton(
                selected = view == each,
                onClick = { viewModel.show(each) },
                shape = SegmentedButtonDefaults.itemShape(index, options.size),
                modifier = Modifier.heightIn(min = 48.dp),
            ) { Text(stringResource(label), maxLines = 1) }
        }
    }
}

/** The plan being looked at, and the menu to change it, make another or delete it. */
@Composable
private fun PlanMenu(data: SemaphoreData, plan: AcademicPlan?, viewModel: SemaphoreViewModel) {
    var open by remember { mutableStateOf(false) }
    Box {
        AssistChip(
            onClick = { open = true },
            label = {
                Text(
                    (if (plan == null) stringResource(R.string.semaphore_original) else stringResource(R.string.semaphore_plan_picker, plan.name)) + " ▾",
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 150.dp),
                )
            },
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            DropdownMenuItem(
                text = { Text((if (plan == null) "✓ " else "") + stringResource(R.string.semaphore_original)) },
                onClick = { open = false; viewModel.showOriginal() },
            )
            data.plans.forEach { each ->
                val current = each.id == plan?.id
                DropdownMenuItem(
                    text = {
                        Text(
                            (if (current) "✓ " else "") + each.name,
                            fontWeight = if (current) FontWeight.SemiBold else FontWeight.Normal,
                        )
                    },
                    onClick = { open = false; viewModel.showPlan(each.id) },
                )
            }
            HorizontalDivider()
            DropdownMenuItem(
                text = { Text("+ " + stringResource(R.string.semaphore_new_plan), color = MaterialTheme.colorScheme.primary) },
                onClick = { open = false; viewModel.startNaming() },
            )
            if (plan != null) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.semaphore_delete_plan)) },
                    enabled = !viewModel.saving,
                    onClick = { open = false; viewModel.askDelete(plan) },
                )
            }
        }
    }
}

/** The card climbing into the band: semester, percentage and the credits bar of Inicio. */
@Composable
private fun Summary(data: SemaphoreData) {
    val summary = data.summary
    Card {
        Row(verticalAlignment = Alignment.Bottom) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = stringResource(R.string.semaphore_level, summary.currentLevel),
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Text(
                    text = stringResource(
                        R.string.semaphore_summary,
                        data.pensum.programName,
                        summary.creditsPassed,
                        summary.totalCredits,
                    ),
                    fontSize = 13.sp,
                    lineHeight = 17.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Text(
                text = "${summary.percentComplete.roundToInt()}%",
                fontSize = 26.sp,
                fontWeight = FontWeight.Bold,
                color = Brand.toned(),
            )
        }
        Spacer(Modifier.height(12.dp))
        CreditsBar(
            passed = summary.creditsPassed,
            inProgress = summary.creditsInProgress,
            total = summary.totalCredits,
        )
    }
}

@Composable
private fun CreditsBar(passed: Int, inProgress: Int, total: Int) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(8.dp)
            .clip(RoundedCornerShape(4.dp))
            .background(MaterialTheme.colorScheme.outlineVariant),
    ) {
        if (total > 0) {
            if (passed > 0) Box(Modifier.weight(passed.toFloat()).fillMaxHeight().background(Passed))
            if (inProgress > 0) {
                Box(Modifier.weight(inProgress.toFloat()).fillMaxHeight().background(InProgress))
            }
            val rest = total - passed - inProgress
            if (rest > 0) Spacer(Modifier.weight(rest.toFloat()))
        }
    }
}

/** `source: TEST` (issue #44): say plainly that none of this is the student's record. */
@Composable
private fun TestNotice() = TestDataNotice(stringResource(R.string.semaphore_test_notice))

/** The pensum as published, each plan, and a new one. The chosen one is what the grid shows. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PlanBar(data: SemaphoreData, plan: AcademicPlan?, viewModel: SemaphoreViewModel) {
    // A flow, not a row that scrolls sideways: the last chip was cut at the edge on a narrow screen (#494).
    FlowRow(
        modifier = Modifier
            .padding(top = 12.dp)
            .fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) { PlanChips(data, plan, viewModel) }
    PlanNote(plan, viewModel)
}

/** Pensum, the plans and "+ Nuevo plan": the chips, to put in a row. */
@Composable
private fun PlanChips(data: SemaphoreData, plan: AcademicPlan?, viewModel: SemaphoreViewModel) {
    run {
        FilterChip(
            selected = plan == null,
            onClick = viewModel::showOriginal,
            label = { Text(stringResource(R.string.semaphore_original)) },
        )
        if (data.plans.isNotEmpty()) PlanPicker(data, plan, viewModel)
        // An action, not one of the set: pink, the colour of what can be touched, rather than an
        // unselected chip that read as switched off.
        AssistChip(
            onClick = viewModel::startNaming,
            enabled = !viewModel.saving,
            label = {
                Text(
                    "+ " + stringResource(R.string.semaphore_new_plan),
                    fontWeight = FontWeight.SemiBold,
                )
            },
            colors = AssistChipDefaults.assistChipColors(labelColor = MaterialTheme.colorScheme.primary),
            border = AssistChipDefaults.assistChipBorder(
                enabled = !viewModel.saving,
                borderColor = MaterialTheme.colorScheme.primary,
            ),
        )
    }
}

@Composable
private fun PlanNote(plan: AcademicPlan?, viewModel: SemaphoreViewModel) {
    if (plan != null) {
        // Stacked: beside the button the explanation was squeezed into half the width (#494).
        Column(modifier = Modifier.fillMaxWidth()) {
            Text(
                text = stringResource(R.string.semaphore_plans_hint),
                modifier = Modifier.fillMaxWidth(),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            TextButton(
                onClick = { viewModel.askDelete(plan) },
                enabled = !viewModel.saving,
                modifier = Modifier.align(Alignment.End),
            ) {
                Text(stringResource(R.string.semaphore_delete_plan))
            }
        }
    }
}

/** The six colours, once, so the grid does not need a label on every row to be read. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Legend() {
    FlowRow(
        modifier = Modifier.padding(top = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        listOf(
            CourseStatus.Passed,
            CourseStatus.InProgress,
            CourseStatus.Eligible,
            CourseStatus.Blocked,
            CourseStatus.Failed,
            CourseStatus.Postponed,
        ).forEach { status ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Swatch(status, Modifier.size(12.dp))
                Spacer(Modifier.width(5.dp))
                Text(
                    text = stringResource(labelOf(status)),
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun LevelSection(level: SemaphoreLevel, current: Boolean, onOpen: (SemaphoreItem) -> Unit) {
    Row(
        modifier = Modifier.padding(top = 20.dp, bottom = 8.dp),
        verticalAlignment = Alignment.Bottom,
    ) {
        Text(
            text = stringResource(
                if (current) R.string.semaphore_current_level else R.string.semaphore_level,
                level.level,
            ),
            modifier = Modifier.weight(1f),
            style = MaterialTheme.typography.titleMedium,
            color = MaterialTheme.colorScheme.onSurface,
        )
        Text(
            text = stringResource(R.string.semaphore_credits, level.credits),
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        level.items.forEach { item -> ItemRow(item, onClick = { onOpen(item) }) }
    }
}

/**
 * The plans, one chip: "Plan: <name> ▾" names the one shown, or the first while Pensum is, and
 * opens a menu of all of them with the current one marked, plus "+ Nuevo plan". Switching between
 * plans is a tap on the chip and one on the plan, however many there are (issue #176).
 */
@Composable
private fun PlanPicker(data: SemaphoreData, plan: AcademicPlan?, viewModel: SemaphoreViewModel) {
    var open by remember { mutableStateOf(false) }
    val named = plan ?: data.plans.first()
    Box {
        FilterChip(
            selected = plan != null,
            onClick = { open = true },
            label = { Text(stringResource(R.string.semaphore_plan_picker, named.name) + " ▾", maxLines = 2) },
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            data.plans.forEach { each ->
                val current = each.id == plan?.id
                DropdownMenuItem(
                    text = {
                        Text(
                            text = (if (current) "✓ " else "") + each.name,
                            fontWeight = if (current) FontWeight.SemiBold else FontWeight.Normal,
                        )
                    },
                    onClick = {
                        open = false
                        viewModel.showPlan(each.id)
                    },
                )
            }
            HorizontalDivider()
            DropdownMenuItem(
                text = {
                    Text(
                        text = "+ " + stringResource(R.string.semaphore_new_plan),
                        color = MaterialTheme.colorScheme.primary,
                    )
                },
                onClick = {
                    open = false
                    viewModel.startNaming()
                },
            )
        }
    }
}

/** The level after the furthest used, empty: says what it is for and how to fill it. */
@Composable
private fun ExtraLevel(level: Int) {
    Text(
        text = stringResource(R.string.semaphore_level, level),
        modifier = Modifier.padding(top = 20.dp, bottom = 8.dp),
        style = MaterialTheme.typography.titleMedium,
        color = MaterialTheme.colorScheme.onSurface,
    )
    Text(
        text = stringResource(R.string.semaphore_extra_level, level),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(12.dp))
            .padding(14.dp),
        fontSize = 13.sp,
        lineHeight = 18.sp,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/**
 * One item, painted by its status. The area's colour is its left edge: the API sends it, and the
 * client only paints it - the same rule as a subject's colour on Inicio.
 */
@Composable
private fun ItemRow(item: SemaphoreItem, onClick: () -> Unit) {
    val (background, foreground) = coloursOf(item.status)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            // The area's edge follows the row's height: a name on two lines makes the row taller (#494).
            .height(IntrinsicSize.Min)
            .clip(ItemShape)
            .background(background)
            .then(
                if (item.status == CourseStatus.Eligible) {
                    Modifier.border(BorderStroke(1.5.dp, Passed.toned()), ItemShape)
                } else {
                    Modifier
                },
            )
            .clickable(onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier
                .width(5.dp)
                .fillMaxHeight()
                .heightIn(min = 56.dp)
                .background(areaColour(item)),
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 12.dp, vertical = 8.dp),
        ) {
            Text(
                text = item.displayName,
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                color = foreground,
                // Two lines, not "Fundamentos de Pro…": the name of a course is what the row is for.
                maxLines = 2,
            )
            Text(
                text = secondLine(item),
                fontSize = 12.sp,
                color = foreground.copy(alpha = 0.8f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Text(
            text = item.entry?.sinuStatus?.takeIf { item.status == CourseStatus.Other }
                ?: stringResource(labelOf(item.status)),
            modifier = Modifier.padding(end = 12.dp),
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            color = foreground,
        )
    }
}

/** Code (or nothing, never `pensumItemCode`), credits, and where a plan moved it from. */
@Composable
private fun secondLine(item: SemaphoreItem): String = listOfNotNull(
    item.displayCode,
    stringResource(R.string.semaphore_credits, item.course.credits),
    item.movedFrom?.let { stringResource(R.string.semaphore_moved_from, it) },
    item.chosenElective?.let { elective ->
        if (elective.offered == false) stringResource(R.string.semaphore_elective_not_offered) else null
    },
).joinToString(" · ")

/** Everything SINU says about one item, and - with a plan open - where it goes in it. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun ItemSheet(
    item: SemaphoreItem,
    data: SemaphoreData,
    plan: AcademicPlan?,
    viewModel: SemaphoreViewModel,
) {
    ModalBottomSheet(onDismissRequest = viewModel::close) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(start = 24.dp, end = 24.dp, bottom = 32.dp),
        ) {
            Text(
                text = item.displayName,
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onSurface,
            )
            item.displayCode?.let {
                Text(text = it, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Spacer(Modifier.height(12.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Swatch(item.status, Modifier.size(14.dp))
                Spacer(Modifier.width(8.dp))
                Text(
                    text = stringResource(labelOf(item.status)),
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }

            Spacer(Modifier.height(8.dp))
            item.entry?.sinuStatus?.let { Detail(R.string.semaphore_detail_sinu_status, it) }
            item.entry?.period?.let { Detail(R.string.semaphore_detail_period, formatPeriod(it)) }
            item.entry?.grade?.let { Detail(R.string.semaphore_detail_grade, formatGrade(it)) }
            Detail(R.string.semaphore_detail_credits, item.course.credits.toString())
            Detail(R.string.semaphore_detail_hours, formatHours(item.course.weeklyHours))
            data.pensum.areas.firstOrNull { it.code == item.course.area }?.let {
                Detail(R.string.semaphore_detail_area, it.name)
            }
            // Only once SINU filled the slot: the title is then the course, and this names the slot
            // it went into. Before that the title already is the slot.
            if (item.course.isElectiveSlot && item.entry?.resolvedName != null) {
                Detail(R.string.semaphore_detail_elective_slot, item.course.name)
            }
            Prerequisites(item, data)

            Text(
                text = stringResource(R.string.semaphore_detail_from_sinu),
                modifier = Modifier.padding(top = 12.dp),
                fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )

            if (item.status.plannable) {
                HorizontalDivider(
                    modifier = Modifier.padding(vertical = 16.dp),
                    color = MaterialTheme.colorScheme.outlineVariant,
                )
                if (plan == null) {
                    Text(
                        text = stringResource(R.string.semaphore_plan_needs_plan),
                        fontSize = 14.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    // Without a plan nothing can be chosen, but the bank is still worth reading
                    // (S-12, #232): what this semester offers for the slot.
                    if (item.course.isElectiveSlot && item.entry?.resolvedSinuCode == null) {
                        LaunchedEffect(Unit) { viewModel.loadBank() }
                        Text(
                            text = stringResource(R.string.semaphore_elective_bank),
                            modifier = Modifier.padding(top = 12.dp, bottom = 4.dp),
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        ElectiveBankList(item, viewModel.bank, chosenCode = null, onChoose = null)
                    }
                } else {
                    PlanSection(item, data, plan, viewModel)
                }
            } else if (item.status == CourseStatus.Failed) {
                HorizontalDivider(
                    modifier = Modifier.padding(vertical = 16.dp),
                    color = MaterialTheme.colorScheme.outlineVariant,
                )
                // Its level is not the plan's to choose: it goes to the next period (#232, #253).
                Text(
                    text = stringResource(R.string.semaphore_failed_repeat_at, item.level),
                    fontSize = 14.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (viewModel.saveFailed) SaveFailed()
        }
    }
}

/** Each prerequisite by its name, with its own status: what is holding a blocked item back. */
@Composable
private fun Prerequisites(item: SemaphoreItem, data: SemaphoreData) {
    if (item.course.prerequisites.isEmpty()) return
    val courses = data.pensum.courses.associateBy { it.pensumItemCode }
    val entries = data.semaphore.courses.associateBy { it.pensumItemCode }
    Text(
        text = stringResource(R.string.semaphore_detail_prerequisites),
        modifier = Modifier.padding(top = 12.dp, bottom = 4.dp),
        fontSize = 13.sp,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    item.course.prerequisites.forEach { code ->
        val course = courses[code] ?: return@forEach
        val status = CourseStatus.of(entries[code], code in data.eligible)
        Row(
            modifier = Modifier.padding(vertical = 3.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Swatch(status, Modifier.size(10.dp))
            Spacer(Modifier.width(8.dp))
            Text(text = course.name, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurface)
        }
    }
}

/**
 * Where the item goes in [plan]: the levels allowedLevels leaves it - never a finished semester -,
 * back to its own when that is one of them, and for an elective
 * slot which course of this semester's bank. Moving it unlocks nothing - the contract is explicit
 * that eligibility ignores plans - so the colour stays what SINU says.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PlanSection(
    item: SemaphoreItem,
    data: SemaphoreData,
    plan: AcademicPlan,
    viewModel: SemaphoreViewModel,
) {
    val current = studentPeriod(data.pensum, data.semaphore).current
    val allowed = allowedLevels(item.status, current, data.pensum.levels, plan)
    Text(
        text = stringResource(R.string.semaphore_plan_level),
        fontSize = 14.sp,
        fontWeight = FontWeight.SemiBold,
        color = MaterialTheme.colorScheme.onSurface,
    )
    FlowRow(
        modifier = Modifier.padding(top = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        allowed.forEach { level ->
            FilterChip(
                selected = level == item.level,
                onClick = { if (level != item.level) viewModel.move(plan, item, level) },
                enabled = !viewModel.saving,
                label = { Text(level.toString()) },
            )
        }
    }
    item.movedFrom?.takeIf { it in allowed }?.let { original ->
        TextButton(onClick = { viewModel.reset(plan, item) }, enabled = !viewModel.saving) {
            Text(stringResource(R.string.semaphore_plan_reset, original))
        }
    }

    if (item.course.isElectiveSlot && item.entry?.resolvedSinuCode == null) {
        ElectiveSection(item, plan, viewModel)
    }
}

@Composable
private fun ElectiveSection(item: SemaphoreItem, plan: AcademicPlan, viewModel: SemaphoreViewModel) {
    var choosing by rememberSaveable { mutableStateOf(false) }
    val chosen = item.chosenElective
    val bank = viewModel.bank
    val chosenName = (bank as? ElectiveBank.Ready)?.offerings?.firstOrNull { it.sinuCode == chosen?.sinuCode }?.name

    Text(
        text = stringResource(R.string.semaphore_elective),
        modifier = Modifier.padding(top = 16.dp),
        fontSize = 14.sp,
        fontWeight = FontWeight.SemiBold,
        color = MaterialTheme.colorScheme.onSurface,
    )
    Text(
        text = when {
            chosen == null -> stringResource(R.string.semaphore_elective_none)
            chosenName != null -> "$chosenName · ${chosen.sinuCode}"
            else -> chosen.sinuCode
        },
        fontSize = 14.sp,
        color = MaterialTheme.colorScheme.onSurface,
    )
    if (chosen?.offered == false) {
        Text(
            text = stringResource(R.string.semaphore_elective_not_offered),
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.error,
        )
    }
    Row {
        TextButton(
            onClick = {
                choosing = true
                viewModel.loadBank()
            },
            enabled = !viewModel.saving,
        ) { Text(stringResource(R.string.semaphore_elective_choose)) }
        if (chosen != null) {
            TextButton(
                onClick = { viewModel.chooseElective(plan, item, null) },
                enabled = !viewModel.saving,
            ) { Text(stringResource(R.string.semaphore_elective_clear)) }
        }
    }

    if (choosing) {
        Text(
            text = stringResource(R.string.semaphore_elective_bank),
            modifier = Modifier.padding(top = 4.dp, bottom = 4.dp),
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        ElectiveBankList(
            item = item,
            bank = bank,
            chosenCode = chosen?.sinuCode,
            onChoose = if (viewModel.saving) {
                null
            } else {
                { code ->
                    choosing = false
                    viewModel.chooseElective(plan, item, code)
                }
            },
        )
    }
}

/**
 * This semester's bank for [item]'s slot. With no [onChoose] it is only to read: the sheet shows it
 * that way when there is no plan to choose into.
 */
@Composable
private fun ElectiveBankList(
    item: SemaphoreItem,
    bank: ElectiveBank,
    chosenCode: String?,
    onChoose: ((String) -> Unit)?,
) {
    when (bank) {
        ElectiveBank.NotAsked, ElectiveBank.Loading -> CircularProgressIndicator(
            modifier = Modifier.size(24.dp),
            color = Brand.toned(),
        )
        ElectiveBank.Failed -> Text(
            text = stringResource(R.string.semaphore_elective_bank_failed),
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.error,
        )
        is ElectiveBank.Ready -> {
            // An offering fills any slot unless it names the ones it fills.
            val offerings = bank.offerings.filter {
                it.slots.isEmpty() || item.course.pensumItemCode in it.slots
            }
            if (offerings.isEmpty()) {
                Text(
                    text = stringResource(R.string.semaphore_elective_bank_empty),
                    fontSize = 13.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            offerings.forEach { offering ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(ItemShape)
                        .then(
                            if (onChoose != null) {
                                Modifier.clickable { onChoose(offering.sinuCode) }
                            } else {
                                Modifier
                            },
                        )
                        .padding(vertical = 10.dp, horizontal = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        Modifier
                            .size(10.dp)
                            .clip(CircleShape)
                            .background(
                                if (offering.sinuCode == chosenCode) {
                                    Passed.toned()
                                } else {
                                    MaterialTheme.colorScheme.outlineVariant
                                },
                            ),
                    )
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(offering.name, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurface)
                        Text(
                            text = "${offering.sinuCode} · " +
                                stringResource(R.string.semaphore_credits, offering.credits),
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun NamePlanDialog(onCreate: (String) -> Unit, onDismiss: () -> Unit) {
    val default = stringResource(R.string.semaphore_plan_default_name)
    var name by rememberSaveable { mutableStateOf(default) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.semaphore_new_plan)) },
        text = {
            Column {
                Text(
                    text = stringResource(R.string.semaphore_plans_hint),
                    fontSize = 14.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(12.dp))
                OutlinedTextField(
                    value = name,
                    // The contract's limit: 1 to 60 characters.
                    onValueChange = { name = it.take(60) },
                    label = { Text(stringResource(R.string.semaphore_plan_name)) },
                    singleLine = true,
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { onCreate(name) }, enabled = name.isNotBlank()) {
                Text(stringResource(R.string.semaphore_create))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.semaphore_cancel)) }
        },
    )
}

@Composable
private fun Detail(@StringRes label: Int, value: String) {
    Row(modifier = Modifier.padding(vertical = 3.dp)) {
        Text(
            text = stringResource(label),
            modifier = Modifier.weight(1f),
            fontSize = 14.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(
            text = value,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.onSurface,
        )
    }
}

@Composable
private fun SaveFailed() {
    Text(
        text = stringResource(R.string.semaphore_save_failed),
        modifier = Modifier.padding(top = 8.dp),
        fontSize = 13.sp,
        color = MaterialTheme.colorScheme.error,
    )
}

@Composable
private fun Message(@StringRes text: Int) {
    Text(
        text = stringResource(text),
        modifier = Modifier.fillMaxWidth(),
        style = MaterialTheme.typography.titleMedium,
        color = MaterialTheme.colorScheme.onSurface,
        textAlign = TextAlign.Center,
    )
}

@Composable
private fun Card(content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(10.dp, CardShape, ambientColor = Brand, spotColor = Brand)
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(horizontal = 18.dp, vertical = 16.dp),
        content = content,
    )
}

/** A small square of a status's colour, outlined the way the row is for an eligible item. */
@Composable
private fun Swatch(status: CourseStatus, modifier: Modifier) {
    val (background, _) = coloursOf(status)
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(3.dp))
            .background(background)
            .then(
                if (status == CourseStatus.Eligible) {
                    Modifier.border(1.5.dp, Passed.toned(), RoundedCornerShape(3.dp))
                } else {
                    Modifier
                },
            ),
    )
}

/**
 * Background and text colour per status. Green, lime, red and grey are the K's; white never goes
 * on the lime (1.5:1), purple does. *Eligible* is the card's own colour with a green edge - free to
 * take, not yet taken - and *blocked* the grey of a course not taken, with softened text. The
 * coloured statuses carry their own contrast and look the same in both themes; the white and the
 * grey ones follow the theme, so a dark grid has no light islands (6.5:1 and more in dark).
 */
@Composable
internal fun coloursOf(status: CourseStatus): Pair<Color, Color> {
    val scheme = MaterialTheme.colorScheme
    val dark = tones.dark
    return when (status) {
        CourseStatus.Passed -> Passed to Color.White
        CourseStatus.InProgress -> InProgress to Brand
        CourseStatus.Eligible -> scheme.surface to scheme.onSurface
        CourseStatus.Blocked ->
            if (dark) scheme.outlineVariant to scheme.onSurface.copy(alpha = 0.75f) else Pending to TextSoft
        CourseStatus.Failed -> ErrorRed to Color.White
        CourseStatus.Postponed -> Postponed to OnPostponed
        CourseStatus.Other -> if (dark) scheme.outlineVariant to scheme.onSurface else Pending to scheme.onSurface
    }
}

@StringRes
private fun labelOf(status: CourseStatus): Int = when (status) {
    CourseStatus.Passed -> R.string.semaphore_status_passed
    CourseStatus.InProgress -> R.string.semaphore_status_in_progress
    CourseStatus.Eligible -> R.string.semaphore_status_eligible
    CourseStatus.Blocked -> R.string.semaphore_status_blocked
    CourseStatus.Failed -> R.string.semaphore_status_failed
    CourseStatus.Postponed -> R.string.semaphore_status_postponed
    CourseStatus.Other -> R.string.semaphore_status_other
}

/** The area's `#RRGGBB`, or the brand purple if the API sent something else. */
private fun areaColour(item: SemaphoreItem): Color = hexColor(item.areaColor, Brand)

/** Asks before a plan goes: it names the plan, says what is lost and what is not, and Cancelar is the way out. */
@Composable
private fun DeletePlanDialog(viewModel: SemaphoreViewModel) {
    val plan = viewModel.deleting ?: return
    AlertDialog(
        onDismissRequest = viewModel::cancelDelete,
        title = { Text(stringResource(R.string.semaphore_delete_plan_title, plan.name)) },
        text = {
            Text(
                text = stringResource(R.string.semaphore_delete_plan_body),
                fontSize = 14.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        },
        confirmButton = {
            TextButton(onClick = viewModel::confirmDelete) { Text(stringResource(R.string.semaphore_delete_confirm)) }
        },
        dismissButton = {
            TextButton(onClick = viewModel::cancelDelete) { Text(stringResource(R.string.semaphore_cancel)) }
        },
    )
}
