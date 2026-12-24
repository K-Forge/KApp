package co.edu.konradlorenz.kapp.data.semaphore

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The taps of Planear against the fake that the repository tests use. */
class PlanPainterTest {
    private val api = SemaphoreRepositoryTest.FakeSemaphore()
    private val repository = SemaphoreRepository(api)
    private val painter = PlanPainter(repository)

    private fun placements() = (repository.state.value as SemaphoreState.Ready).data.plans.single().placements

    private fun start() = runBlocking {
        repository.load()
        painter.begin("p1")
    }

    @Test
    fun `painting a course twice, undo goes back to where it was, not to the start`() = runBlocking {
        start()
        painter.paint("p1", "F", 1)
        painter.paint("p1", "F", 2)

        painter.undo("p1")
        assertEquals(listOf(Placement("F", 1, null, null)), placements())

        painter.undo("p1")
        assertEquals(emptyList<Placement>(), placements())
        assertNull(painter.undo("p1"))
    }

    @Test
    fun `two undos at once take back two steps, not the same one twice`() = runBlocking {
        start()
        painter.paint("p1", "F", 1)
        painter.paint("p1", "F", 2)

        listOf(
            async(Dispatchers.Default) { painter.undo("p1") },
            async(Dispatchers.Default) { painter.undo("p1") },
        ).awaitAll()

        assertEquals(emptyList<Placement>(), placements())
        assertEquals(emptyList<UndoStep>(), painter.steps)
    }

    @Test
    fun `a tap that does not move the course writes nothing`() = runBlocking {
        start()
        assertEquals(Painted.Refused(CourseStatus.Passed), painter.paint("p1", "A", 5))
        assertEquals(Painted.Refused(CourseStatus.InProgress), painter.paint("p1", "C", 5))
        assertEquals(Painted.Nothing, painter.paint("p1", "F", 3))
        assertEquals(emptyList<Pair<String, PlacementRequest>>(), api.placed)
        assertTrue(painter.steps.isEmpty())
    }

    @Test
    fun `a refused write leaves no step`() = runBlocking {
        start()
        api.writesFail = true
        assertEquals(Painted.NotSaved(WriteResult.Offline), painter.paint("p1", "F", 1))
        assertTrue(painter.steps.isEmpty())
    }

    @Test
    fun `a write in flight when the plan changes does not land in the other plan's list`() = runBlocking {
        start()
        api.gate = CompletableDeferred()
        api.started = CompletableDeferred()
        val painting = async(Dispatchers.Default) { painter.paint("p1", "F", 1) }
        api.started!!.await()

        painter.begin("p2")
        api.gate!!.complete(Unit)
        painting.await()

        assertTrue(painter.steps.isEmpty())
        assertNull(painter.undo("p2"))
    }

    @Test
    fun `leaving Planear forgets the steps`() = runBlocking {
        start()
        painter.paint("p1", "F", 1)
        painter.clear()
        assertTrue(painter.steps.isEmpty())
    }
}
