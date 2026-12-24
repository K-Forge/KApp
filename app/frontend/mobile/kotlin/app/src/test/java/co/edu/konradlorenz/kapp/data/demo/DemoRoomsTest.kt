package co.edu.konradlorenz.kapp.data.demo

import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.data.schedule.SpaceDetail
import co.edu.konradlorenz.kapp.data.schedule.WeekAgenda
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The demo shows both answers "Cómo llegar" gives (#298): a room the plan draws (Sala de cómputo 1
 * of the Casa Medio Universitario, as in the real map) and one the map knows but has not drawn
 * (EC 405, like the real Edificio Central). Every room the demo's spaces draw is drawn, the same,
 * on the floor the demo already has: nothing is placed anywhere the floors do not say.
 */
class DemoRoomsTest {

    private val json = Json { ignoreUnknownKeys = true }
    private val api = File("src/demo/assets/demo/get/api")

    private inline fun <reified T> read(file: File): T = json.decodeFromString(file.readText())

    private fun floorOf(space: SpaceDetail): FloorPlan =
        read(File(api, "map/buildings/${space.building.code}/floors/${space.floor.code}.json"))

    private val spaces get() = File(api, "map/spaces").listFiles { f -> f.extension == "json" }.orEmpty().map { read<SpaceDetail>(it) }

    @Test
    fun `every room the demo draws is the one its floor draws`() {
        val drawn = spaces.filter { it.placed }
        assertTrue("the demo has no drawn room", drawn.isNotEmpty())
        drawn.forEach { space ->
            val onFloor = floorOf(space).placed.firstOrNull { it.code == space.code }
            assertNotNull("${space.building.code} ${space.code} is not drawn on its floor", onFloor)
            assertEquals(space.shape, onFloor!!.shape)
        }
    }

    @Test
    fun `a room the demo does not draw is not drawn on its floor either`() {
        spaces.filterNot { it.placed }.forEach { space ->
            assertFalse(
                "${space.building.code} ${space.code} is drawn on its floor but not by its space",
                floorOf(space).placed.any { it.code == space.code },
            )
        }
    }

    @Test
    fun `the demo has both a drawn and an undrawn room`() {
        assertTrue(spaces.any { it.placed && it.doorCode == null })
        assertTrue(spaces.any { !it.placed && it.code == "405" })
    }

    @Test
    fun `the week has the rooms the day has and a room the map draws`() {
        val week = read<WeekAgenda>(File(api, "schedule/me/week.json"))
        val rooms = week.days.values.flatten().associate { it.sectionCode to it.room }

        assertEquals("405", rooms.getValue("4127"))
        assertEquals("P2-SALA-COMPUTO-1", rooms.getValue("4140"))
    }
}
