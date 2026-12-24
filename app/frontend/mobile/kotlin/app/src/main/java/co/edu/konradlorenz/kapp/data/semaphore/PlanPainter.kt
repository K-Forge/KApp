package co.edu.konradlorenz.kapp.data.semaphore

import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** One painted course, to take back: the plan it was in, and where it was ([previous] `null` is its pensum level). */
data class UndoStep(val planId: String, val course: PensumCourse, val previous: Placement?)

/** What a tap in Planear came to. */
sealed interface Painted {
    /** The course was already there, or the plan is gone: nothing was written. */
    data object Nothing : Painted

    /** A course that does not move says why, by its [status]. */
    data class Refused(val status: CourseStatus) : Painted

    /** One write, and the line it left in the wrong order, if any. */
    data class Placed(val notice: OrderNotice?) : Painted

    /** The write did not go through; nothing changed. */
    data class NotSaved(val result: WriteResult) : Painted
}

/**
 * The taps of Planear, one at a time. Every read that decides what a tap does - the plan, the course,
 * where it was - happens inside the lock, after the tap before it has landed, so two quick taps
 * never act on the same old state. The undo steps belong to [planId], the plan being planned: a
 * write that lands after the student left that plan is kept out of the list.
 */
class PlanPainter(private val repository: SemaphoreRepository) {
    private val lock = Mutex()
    private var planId: String? = null

    /** The steps Deshacer takes back, last one last. */
    var steps: List<UndoStep> = emptyList()
        private set

    /** The plan being planned from now on (`null` for none). Forgets the steps of any other. */
    fun begin(planId: String?) {
        if (this.planId == planId) return
        this.planId = planId
        steps = emptyList()
    }

    /** Forgets the steps, keeping the plan: the student is done planning. */
    fun clear() {
        steps = emptyList()
    }

    suspend fun paint(plan: String, code: String, level: Int): Painted = lock.withLock {
        val data = (repository.state.value as? SemaphoreState.Ready)?.data ?: return Painted.Nothing
        val current = data.plans.firstOrNull { it.id == plan } ?: return Painted.Nothing
        val items = buildSemaphore(data.pensum, data.semaphore, data.eligible, current).flatMap { it.items }
        val item = items.firstOrNull { it.course.pensumItemCode == code } ?: return Painted.Nothing
        when (val outcome = paintOutcome(item, level)) {
            PaintOutcome.Same -> Painted.Nothing
            is PaintOutcome.Refused -> Painted.Refused(outcome.status)
            is PaintOutcome.Place -> {
                val before = current.placements.firstOrNull { it.pensumItemCode == code }
                val result = repository.placeResult(plan, item.course, outcome.level, item.chosenElective?.sinuCode)
                if (result != WriteResult.Ok) return Painted.NotSaved(result)
                if (planId == plan) steps = steps + UndoStep(plan, item.course, before)
                Painted.Placed(noticeAfter(code, plan))
            }
        }
    }

    /** Takes back the last step of [plan]; `null` when there is none to take back. */
    suspend fun undo(plan: String): WriteResult? = lock.withLock {
        val step = steps.lastOrNull()?.takeIf { it.planId == plan && planId == plan } ?: return null
        val previous = step.previous
        val result = if (previous == null) {
            repository.resetResult(plan, step.course)
        } else {
            repository.placeResult(plan, step.course, previous.plannedLevel, previous.electiveSinuCode)
        }
        if (result == WriteResult.Ok && planId == plan) steps = steps.dropLast(1)
        result
    }

    private fun noticeAfter(code: String, planId: String): OrderNotice? {
        val data = (repository.state.value as? SemaphoreState.Ready)?.data ?: return null
        val plan = data.plans.firstOrNull { it.id == planId } ?: return null
        val items = buildSemaphore(data.pensum, data.semaphore, data.eligible, plan).flatMap { it.items }
        val warnings = orderWarnings(items, canvasLinks(data.pensum), studentPeriod(data.pensum, data.semaphore))
        return orderNotice(code, items, warnings)
    }
}
