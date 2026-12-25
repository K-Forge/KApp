package co.edu.konradlorenz.kapp.ui.semaphore

import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreData
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepository
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepositoryTest
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreState
import co.edu.konradlorenz.kapp.data.semaphore.WriteResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import java.io.IOException
import org.junit.Test

class SemaphoreViewModelTest {
    private val api = SemaphoreRepositoryTest.FakeSemaphore()
    private val repository = SemaphoreRepository(api)
    private val model by lazy { SemaphoreViewModel(repository, CoroutineScope(Dispatchers.Unconfined)) }

    private fun data(): SemaphoreData = model.let { _ -> (repository.state.value as SemaphoreState.Ready).data }

    @Test
    fun `Planear with the plans unread reads them again and goes on when they arrive`() {
        api.plansError = IOException("timeout")
        runBlocking { repository.load() }
        api.plansError = null

        model.startPlanning(data(), "Mi plan")

        assertTrue(model.planning)
        assertTrue(data().plansRead)
        assertEquals(null, model.notice)
    }

    @Test
    fun `Planear with the plans still unread says so and creates nothing`() {
        api.plansError = IOException("timeout")
        runBlocking { repository.load() }

        model.startPlanning(data(), "Mi plan")

        assertFalse(model.planning)
        assertEquals(PlanNotice.PlansNotRead, model.notice)
        assertTrue(data().plans.isEmpty())
    }

    @Test
    fun `a new plan with the plans unread reads them again first`() {
        api.plansError = IOException("timeout")
        runBlocking { repository.load() }
        api.plansError = null

        model.startNaming()

        assertTrue(model.naming)
    }

    @Test
    fun `a new plan with the plans still unread says so and asks for no name`() {
        api.plansError = IOException("timeout")
        runBlocking { repository.load() }

        model.startNaming()

        assertFalse(model.naming)
        assertEquals(PlanNotice.PlansNotRead, model.notice)
    }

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

        model.askDelete(data().plans.single())
        model.confirmDelete()

        assertEquals(PlanNotice.NotSaved(WriteResult.Failed), model.notice)
    }

    @Test
    fun `asking to delete a plan deletes nothing until it is confirmed`() {
        val plan = data().plans.single()

        model.askDelete(plan)
        assertEquals(plan, model.deleting)
        assertEquals(1, data().plans.size)

        model.cancelDelete()
        assertEquals(null, model.deleting)
        assertEquals(1, data().plans.size)

        model.askDelete(plan)
        model.confirmDelete()
        assertEquals(null, model.deleting)
        assertTrue(data().plans.isEmpty())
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
