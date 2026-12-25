package co.edu.konradlorenz.kapp.ui.semaphore

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import java.io.Closeable
import kotlin.coroutines.CoroutineContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import co.edu.konradlorenz.kapp.KAppApplication
import co.edu.konradlorenz.kapp.data.semaphore.AcademicPlan
import co.edu.konradlorenz.kapp.data.semaphore.CourseStatus
import co.edu.konradlorenz.kapp.data.semaphore.OrderNotice
import co.edu.konradlorenz.kapp.data.semaphore.Painted
import co.edu.konradlorenz.kapp.data.semaphore.PlanPainter
import co.edu.konradlorenz.kapp.data.semaphore.UndoStep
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

/** What Planear tells the student after a tap, in plain words. The screen turns it into text. */
sealed interface PlanNotice {
    data class Refused(val status: CourseStatus) : PlanNotice
    data class Order(val notice: OrderNotice) : PlanNotice
    data class NotSaved(val result: WriteResult) : PlanNotice
    data class PlanCreated(val name: String) : PlanNotice

    /** The plans could not be read, so none is created: it could duplicate or hide the ones that exist. */
    data object PlansNotRead : PlanNotice
}

/** The elective bank, read when a slot's sheet asks for it. */
sealed interface ElectiveBank {
    data object NotAsked : ElectiveBank
    data object Loading : ElectiveBank
    data class Ready(val offerings: List<ElectiveOffering>) : ElectiveBank
    data object Failed : ElectiveBank
}

/** The scope the screen's work runs in; closed with the view model. */
private class MainScope : Closeable, CoroutineScope {
    override val coroutineContext: CoroutineContext = SupervisorJob() + Dispatchers.Main.immediate
    override fun close() = coroutineContext.cancel()
}

/**
 * The Semáforo tab (issue #44): the student's semáforo, read-only, and the one thing they write -
 * their plans. There is no action anywhere here that changes a status or a grade, because the
 * contract has none: those are SINU's.
 *
 * [scope] is the main one on a phone; a test hands in its own, which never touches the main thread.
 */
class SemaphoreViewModel(
    private val repository: SemaphoreRepository,
    scope: CoroutineScope = MainScope(),
) : ViewModel(scope) {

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

    private val painter = PlanPainter(repository)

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
        painter.begin(null)
    }

    fun showPlan(id: String) {
        selection = PlanSelection.Plan(id)
        painter.begin(id)
        undo = painter.steps
    }

    /**
     * Starts Planear. It paints on a plan, so with none shown the first plan is, and with no plan
     * at all one is created, named [defaultName]: the first use creates it. If that cannot be done
     * the student is not left in Planear: the screen says why.
     */
    fun startPlanning(data: SemaphoreData, defaultName: String) {
        selected = null
        notice = null
        if (!data.plansRead) {
            // Planear is the way out: read the plans again, and go on if they arrive.
            viewModelScope.launch {
                val ready = if (repository.rereadPlans()) (state.value as? SemaphoreState.Ready)?.data else null
                if (ready != null) startPlanning(ready, defaultName) else notice = PlanNotice.PlansNotRead
            }
            return
        }
        planning = true
        planOf(data)?.let { painter.begin(it.id); undo = painter.steps; return }
        val existing = data.plans.firstOrNull { it.primary } ?: data.plans.firstOrNull()
        if (existing != null) {
            showPlan(existing.id)
        } else {
            write {
                val created = repository.createPlan(defaultName)
                if (created == null) {
                    planning = false
                    notice = PlanNotice.NotSaved(WriteResult.Failed)
                } else {
                    selection = PlanSelection.Plan(created.id)
                    painter.begin(created.id)
                    undo = painter.steps
                    notice = PlanNotice.PlanCreated(created.name)
                }
                created != null
            }
        }
    }

    fun stopPlanning() {
        planning = false
        painter.clear()
        undo = painter.steps
        notice = null
    }

    fun choosePen(level: Int) {
        pen = level
    }

    fun dismissNotice() {
        notice = null
    }

    /** One tap in Planear: [code] to pensum level [level] of [plan]. Taps queue: none is lost. */
    fun paint(plan: AcademicPlan, code: String, level: Int) {
        viewModelScope.launch {
            val result = painter.paint(plan.id, code, level)
            if (painter.steps.size != undo.size || result is Painted.Placed) undo = painter.steps
            when (result) {
                Painted.Nothing -> Unit
                is Painted.Refused -> notice = PlanNotice.Refused(result.status)
                is Painted.NotSaved -> notice = PlanNotice.NotSaved(result.result)
                is Painted.Placed -> notice = result.notice?.let { PlanNotice.Order(it) }
            }
        }
    }

    /** Takes back the last painted course. */
    fun undoLast(plan: AcademicPlan) {
        viewModelScope.launch {
            val result = painter.undo(plan.id) ?: return@launch
            undo = painter.steps
            notice = if (result == WriteResult.Ok) null else PlanNotice.NotSaved(result)
        }
    }

    fun startNaming() {
        if ((state.value as? SemaphoreState.Ready)?.data?.plansRead == false) {
            viewModelScope.launch {
                if (repository.rereadPlans()) naming = true else notice = PlanNotice.PlansNotRead
            }
            return
        }
        naming = true
    }

    fun stopNaming() {
        naming = false
    }

    fun createPlan(name: String) = write {
        naming = false
        val created = repository.createPlan(name.trim())
        if (created != null) {
            selection = PlanSelection.Plan(created.id)
            painter.begin(created.id)
            undo = painter.steps
        } else {
            notice = PlanNotice.NotSaved(WriteResult.Failed)
        }
        created != null
    }

    /** The plan the student asked to delete and has not yet confirmed: a plan is theirs, so it is never lost on one tap. */
    var deleting by mutableStateOf<AcademicPlan?>(null)
        private set

    fun askDelete(plan: AcademicPlan) {
        deleting = plan
    }

    fun cancelDelete() {
        deleting = null
    }

    fun confirmDelete() {
        val plan = deleting ?: return
        deleting = null
        deletePlan(plan)
    }

    private fun deletePlan(plan: AcademicPlan) = write {
        repository.deletePlan(plan.id).also {
            if (it) {
                selection = PlanSelection.Default
                planning = false
                painter.begin(null)
                undo = painter.steps
            } else {
                notice = PlanNotice.NotSaved(WriteResult.Failed)
            }
        }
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
