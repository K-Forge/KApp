package co.edu.konradlorenz.kapp.data.map

import co.edu.konradlorenz.kapp.data.demo.DemoBackend
import co.edu.konradlorenz.kapp.data.network.KAppApi
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the directions screen says (#301): how precise, the walk as an estimate, and never a promise about stairs. */
class DirectionsViewTest {

    private val demo = File("src/demo/assets/demo")

    private fun demo(file: String) =
        KAppApi.json.decodeFromString<DirectionsDto>(File(demo, "get/api/map/directions/$file.json").readText()).toDirections()

    @Test
    fun `an unplaced room says how little is known and has no promise about stairs`() {
        val lines = demo("EC-405").lines(stepFreeAsked = false)

        assertEquals("Sabemos el piso y el ala, pero no el lugar exacto del salón.", lines.precision)
        assertNull(lines.stepFree)
        assertEquals(3, lines.steps.size)
    }

    @Test
    fun `asking for no stairs while the map does not know says it is not known`() {
        val lines = demo("EC-405.stepfree").lines(stepFreeAsked = true)

        assertEquals("Nadie ha comprobado todavía que todo el camino sea sin escaleras.", lines.stepFree)
        assertFalse(lines.steps.any { it.contains("Escalera") })
        assertTrue(lines.steps.any { it.contains("Ascensor") })
    }

    @Test
    fun `a room with only stairs and no stairs asked has no trip between floors, and says it is not known`() {
        val lines = demo("MU-P2-SALA-COMPUTO-1.stepfree").lines(stepFreeAsked = true)

        assertEquals(2, lines.steps.size)
        assertEquals("Nadie ha comprobado todavía que todo el camino sea sin escaleras.", lines.stepFree)
    }

    @Test
    fun `an answer the map did give is said even when nobody asked`() {
        val no = demo("EC-405").copy(stepFree = StepFree.No)
        val yes = demo("EC-405").copy(stepFree = StepFree.Yes)

        assertEquals("Para llegar hay que usar escaleras.", no.lines(false).stepFree)
        assertEquals("Se puede llegar sin escaleras.", yes.lines(true).stepFree)
    }

    @Test
    fun `the walk is on the step that walks, as an estimate`() {
        val walking = demo("EC-405").copy(
            walk = Walk(120, 4),
            steps = listOf(DirectionStep.WalkToBuilding("Cra. 9 Bis # 62-43"), DirectionStep.FindSpace("Piso 4", "C")),
        )

        assertEquals(
            "Camina hasta Edificio Central, Cra. 9 Bis # 62-43. Son aprox. 4 min caminando.",
            walking.lines(false).steps[0],
        )
        assertFalse(walking.lines(false).steps[1].contains("min"))
    }

    @Test
    fun `without a walk estimate none is said`() {
        val noWalk = demo("EC-405").copy(walk = null, steps = listOf(DirectionStep.WalkToBuilding(null)))

        assertEquals("Camina hasta Edificio Central.", noWalk.lines(false).steps.single())
    }

    @Test
    fun `the demo has directions for each class it shows, and for no stairs`() {
        listOf("EC" to "405", "EC" to "508", "MU" to "P2-SALA-COMPUTO-1").forEach { (building, room) ->
            listOf(false, true).forEach { stepFree ->
                val path = DemoBackend.directionsAsset(building, room, stepFree)
                assertTrue("missing $path", File(demo, path).isFile)
                assertNotNull(demo(path.removePrefix("get/api/map/directions/").removeSuffix(".json")))
            }
        }
        assertEquals(Walk(310, 4), demo("EC-405.walk").walk)
        assertEquals("get/api/map/directions/EC-405.walk.json", DemoBackend.directionsAsset("EC", "405", false, "MU"))
        assertEquals("get/api/map/directions/EC-405.stepfree.json", DemoBackend.directionsAsset("EC", "405", true))
    }
}
