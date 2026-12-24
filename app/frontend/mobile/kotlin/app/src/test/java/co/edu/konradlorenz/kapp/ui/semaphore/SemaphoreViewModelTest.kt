package co.edu.konradlorenz.kapp.ui.semaphore

import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreData
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepository
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepositoryTest
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreState
import co.edu.konradlorenz.kapp.data.semaphore.WriteResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SemaphoreViewModelTest {
    private val api = SemaphoreRepositoryTest.FakeSemaphore()
    private val repository = SemaphoreRepository(api)
    private val model by lazy { SemaphoreViewModel(repository, CoroutineScope(Dispatchers.Unconfined)) }

    private fun data(): SemaphoreData = model.let { _ -> (repository.state.value as SemaphoreState.Ready).data }

    @Test
    fun `the first use of Planear with no plan and no network leaves Planear and says why`() {
        api.noPlans = true
        api.writesFail = true

        model.startPlanning(data(), "Mi plan")

        assertFalse(model.planning)
        assertEquals(PlanNotice.NotSaved(WriteResult.Failed), model.notice)
    }

    @Test
    fun `the first use with no plan creates one and plans on it`() {
        api.noPlans = true

        model.startPlanning(data(), "Mi plan")

        assertTrue(model.planning)
        assertEquals(PlanNotice.PlanCreated("Mi plan"), model.notice)
    }

    @Test
    fun `a plan that cannot be deleted says so on the canvas too`() {
        api.writesFail = true

        model.deletePlan(data().plans.single())

        assertEquals(PlanNotice.NotSaved(WriteResult.Failed), model.notice)
    }

    @Test
    fun `painting twice and undoing goes back one step`() {
        val plan = data().plans.single()
        model.startPlanning(data(), "Mi plan")

        model.paint(plan, "F", 1)
        model.paint(plan, "F", 2)
        model.undoLast(plan)

        assertEquals(1, model.undo.size)
        assertEquals(1, data().plans.single().placements.single().plannedLevel)
    }

    @Test
    fun `leaving the plan clears what could be undone`() {
        val plan = data().plans.single()
        model.startPlanning(data(), "Mi plan")
        model.paint(plan, "F", 1)

        model.stopPlanning()

        assertTrue(model.undo.isEmpty())
    }
}
