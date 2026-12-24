package co.edu.konradlorenz.kapp.ui.semaphore

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import co.edu.konradlorenz.kapp.KAppApplication
import co.edu.konradlorenz.kapp.data.semaphore.AcademicPlan
import co.edu.konradlorenz.kapp.data.semaphore.CourseStatus
import co.edu.konradlorenz.kapp.data.semaphore.OrderNotice
import co.edu.konradlorenz.kapp.data.semaphore.PaintOutcome
import co.edu.konradlorenz.kapp.data.semaphore.PensumCourse
import co.edu.konradlorenz.kapp.data.semaphore.Placement
import co.edu.konradlorenz.kapp.data.semaphore.WriteResult
import co.edu.konradlorenz.kapp.data.semaphore.buildSemaphore
import co.edu.konradlorenz.kapp.data.semaphore.canvasLinks
import co.edu.konradlorenz.kapp.data.semaphore.orderNotice
import co.edu.konradlorenz.kapp.data.semaphore.orderWarnings
import co.edu.konradlorenz.kapp.data.semaphore.paintOutcome
import co.edu.konradlorenz.kapp.data.semaphore.studentPeriod
import co.edu.konradlorenz.kapp.data.semaphore.ElectiveOffering
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreData
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreItem
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepository
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreState
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** Which arrangement the grid shows. */
sealed interface PlanSelection {
    /** The primary plan if there is one, as the contract says the app opens on; else the pensum. */
    data object Default : PlanSelection

    /** The pensum as published: the *Semáforo Original*. */
    data object Original : PlanSelection

    data class Plan(val id: String) : PlanSelection
}

/** How the semáforo is shown: the canvas, or the list of every semester. */
enum class SemaphoreView { Canvas, List }

/** One painted course, to take back: where it was before ([previous] `null` is its pensum level). */
data class UndoStep(val course: PensumCourse, val previous: Placement?)

/** What Planear tells the student after a tap, in plain words. The screen turns it into text. */
sealed interface PlanNotice {
    data class Refused(val status: CourseStatus) : PlanNotice
    data class Order(val notice: OrderNotice) : PlanNotice
    data class NotSaved(val result: WriteResult) : PlanNotice
    data class PlanCreated(val name: String) : PlanNotice
}

/** The elective bank, read when a slot's sheet asks for it. */
sealed interface ElectiveBank {
    data object NotAsked : ElectiveBank
    data object Loading : ElectiveBank
    data class Ready(val offerings: List<ElectiveOffering>) : ElectiveBank
    data object Failed : ElectiveBank
}

/**
 * The Semáforo tab (issue #44): the student's semáforo, read-only, and the one thing they write -
 * their plans. There is no action anywhere here that changes a status or a grade, because the
 * contract has none: those are SINU's.
 */
class SemaphoreViewModel(private val repository: SemaphoreRepository) : ViewModel() {

    val state: StateFlow<SemaphoreState> = repository.state

    var selection by mutableStateOf<PlanSelection>(PlanSelection.Default)
        private set

    /** The item whose sheet is open, by `pensumItemCode`. */
    var openItem by mutableStateOf<String?>(null)
        private set

    var naming by mutableStateOf(false)
        private set

    /** A plan write in flight, so nothing fires twice. */
    var saving by mutableStateOf(false)
        private set

    /** The last plan write was refused or did not arrive. Cleared by the next one. */
    var saveFailed by mutableStateOf(false)
        private set

    /** The view the student chose, or `null` while the screen picks one for them. */
    var view by mutableStateOf<SemaphoreView?>(null)
        private set

    var colouring by mutableStateOf(CanvasColouring.Semester)
        private set

    /** The course tapped on the canvas, by `pensumItemCode`: its chain is lit. */
    var selected by mutableStateOf<String?>(null)
        private set

    /** Planear: tapping a course paints it with [pen] instead of selecting it. */
    var planning by mutableStateOf(false)
        private set

    /** The pensum level being painted, or `null` for the first one the palette offers. */
    var pen by mutableStateOf<Int?>(null)
        private set

    var undo by mutableStateOf<List<UndoStep>>(emptyList())
        private set

    var notice by mutableStateOf<PlanNotice?>(null)
        private set

    /** Where the student was on the canvas, to come back to it after a turn or another tab. */
    var canvasMemory: CanvasMemory? = null

    private val paintWrites = Mutex()

    var bank by mutableStateOf<ElectiveBank>(ElectiveBank.NotAsked)
        private set

    init {
        viewModelScope.launch { repository.load() }
    }

    fun retry() {
        viewModelScope.launch { repository.load() }
    }

    /** The plan the grid is drawn with under [selection], or `null` for the pensum as published. */
    fun planOf(data: SemaphoreData): AcademicPlan? = when (val chosen = selection) {
        PlanSelection.Default -> data.plans.firstOrNull { it.primary } ?: data.plans.firstOrNull()
        PlanSelection.Original -> null
        is PlanSelection.Plan -> data.plans.firstOrNull { it.id == chosen.id }
    }

    fun show(view: SemaphoreView) {
        this.view = view
    }

    fun toggleColouring() {
        colouring = if (colouring == CanvasColouring.Semester) CanvasColouring.Status else CanvasColouring.Semester
    }

    fun select(code: String?) {
        selected = code
    }

    fun showOriginal() {
        selection = PlanSelection.Original
        stopPlanning()
    }

    fun showPlan(id: String) {
        selection = PlanSelection.Plan(id)
        undo = emptyList()
    }

    /**
     * Starts Planear. It paints on a plan, so with none shown the first plan is, and with no plan
     * at all one is created, named [defaultName]: the first use creates it.
     */
    fun startPlanning(data: SemaphoreData, defaultName: String) {
        planning = true
        selected = null
        notice = null
        if (planOf(data) != null) return
        val existing = data.plans.firstOrNull { it.primary } ?: data.plans.firstOrNull()
        if (existing != null) {
            showPlan(existing.id)
        } else {
            write {
                repository.createPlan(defaultName)?.also {
                    selection = PlanSelection.Plan(it.id)
                    notice = PlanNotice.PlanCreated(it.name)
                } != null
            }
        }
    }

    fun stopPlanning() {
        planning = false
        undo = emptyList()
        notice = null
    }

    fun choosePen(level: Int) {
        pen = level
    }

    fun dismissNotice() {
        notice = null
    }

    /**
     * One tap in Planear: [item] to pensum level [level] of [plan], one write. A course that does
     * not move says why; a write the server refuses leaves the plan as it was and says why. After
     * a write, a line left in the wrong order is named. Taps queue, so none is lost while one is
     * being saved.
     */
    fun paint(plan: AcademicPlan, item: SemaphoreItem, level: Int) {
        when (val outcome = paintOutcome(item, level)) {
            PaintOutcome.Same -> Unit
            is PaintOutcome.Refused -> notice = PlanNotice.Refused(outcome.status)
            is PaintOutcome.Place -> viewModelScope.launch {
                paintWrites.withLock {
                    val before = plan.placements.firstOrNull { it.pensumItemCode == item.course.pensumItemCode }
                    val result = repository.placeResult(plan.id, item.course, outcome.level, item.chosenElective?.sinuCode)
                    if (result != WriteResult.Ok) {
                        notice = PlanNotice.NotSaved(result)
                        return@withLock
                    }
                    undo = undo + UndoStep(item.course, before)
                    notice = orderNoticeAfter(item.course.pensumItemCode, plan.id)?.let { PlanNotice.Order(it) }
                }
            }
        }
    }

    /** Takes back the last painted course. */
    fun undoLast(plan: AcademicPlan) {
        val step = undo.lastOrNull() ?: return
        viewModelScope.launch {
            paintWrites.withLock {
                val previous = step.previous
                val result = if (previous == null) {
                    repository.resetResult(plan.id, step.course)
                } else {
                    repository.placeResult(plan.id, step.course, previous.plannedLevel, previous.electiveSinuCode)
                }
                if (result == WriteResult.Ok) {
                    undo = undo.dropLast(1)
                    notice = null
                } else {
                    notice = PlanNotice.NotSaved(result)
                }
            }
        }
    }

    private fun orderNoticeAfter(code: String, planId: String): OrderNotice? {
        val data = (state.value as? SemaphoreState.Ready)?.data ?: return null
        val plan = data.plans.firstOrNull { it.id == planId } ?: return null
        val items = buildSemaphore(data.pensum, data.semaphore, data.eligible, plan).flatMap { it.items }
        val warnings = orderWarnings(items, canvasLinks(data.pensum), studentPeriod(data.pensum, data.semaphore))
        return orderNotice(code, items, warnings)
    }

    fun startNaming() {
        naming = true
    }

    fun stopNaming() {
        naming = false
    }

    fun createPlan(name: String) = write {
        naming = false
        repository.createPlan(name.trim())?.also { selection = PlanSelection.Plan(it.id) } != null
    }

    fun deletePlan(plan: AcademicPlan) = write {
        repository.deletePlan(plan.id).also { if (it) selection = PlanSelection.Default }
    }

    fun open(item: SemaphoreItem) {
        openItem = item.course.pensumItemCode
        saveFailed = false
    }

    fun close() {
        openItem = null
    }

    /** Puts [item] at [level] in [plan], keeping the elective chosen for it, if any. */
    fun move(plan: AcademicPlan, item: SemaphoreItem, level: Int) = write {
        if (level == item.course.level && item.chosenElective == null) {
            repository.reset(plan.id, item.course)
        } else {
            repository.place(plan.id, item.course, level, item.chosenElective?.sinuCode)
        }
    }

    fun reset(plan: AcademicPlan, item: SemaphoreItem) = write {
        repository.reset(plan.id, item.course)
    }

    /** [code] `null` takes the chosen elective away and leaves the slot where it is. */
    fun chooseElective(plan: AcademicPlan, item: SemaphoreItem, code: String?) = write {
        if (code == null && item.movedFrom == null) {
            repository.reset(plan.id, item.course)
        } else {
            repository.place(plan.id, item.course, item.level, code)
        }
    }

    fun loadBank() {
        if (bank is ElectiveBank.Ready || bank is ElectiveBank.Loading) return
        bank = ElectiveBank.Loading
        viewModelScope.launch {
            bank = repository.electives()?.let { ElectiveBank.Ready(it) } ?: ElectiveBank.Failed
        }
    }

    private fun write(action: suspend () -> Boolean) {
        if (saving) return
        saving = true
        saveFailed = false
        viewModelScope.launch {
            saveFailed = !action()
            saving = false
        }
    }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                SemaphoreViewModel((this[APPLICATION_KEY] as KAppApplication).container.semaphore)
            }
        }
    }
}
