package co.edu.konradlorenz.kapp.data.demo

import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.data.schedule.SpaceDetail
import co.edu.konradlorenz.kapp.data.schedule.WeekAgenda
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The demo shows both answers "Cómo llegar" gives (#298): a room drawn on its floor (BI 301) and
 * one the map knows but has not drawn (EC 405, like the real Edificio Central). The week gives the
 * same rooms as the day, so Horario and Inicio agree.
 */
class DemoRoomsTest {

    private val json = Json { ignoreUnknownKeys = true }
    private val api = File("src/demo/assets/demo/get/api")

    private inline fun <reified T> read(path: String): T = json.decodeFromString(File(api, path).readText())

    @Test
    fun `BI 301 is drawn, and drawn on the floor its space names`() {
        val space = read<SpaceDetail>("map/spaces/BI-301.json")
        val floor = read<FloorPlan>("map/buildings/BI/floors/${space.floor.code}.json")

        assertTrue(space.placed)
        assertEquals(space.shape, floor.placed.single { it.code == space.code }.shape)
    }

    @Test
    fun `EC 405 is known but not drawn, on the floor its space names`() {
        val space = read<SpaceDetail>("map/spaces/EC-405.json")
        val floor = read<FloorPlan>("map/buildings/EC/floors/${space.floor.code}.json")

        assertFalse(space.placed)
        assertTrue(floor.unplaced.any { it.code == space.code })
    }

    @Test
    fun `the week has the rooms the day has`() {
        val week = read<WeekAgenda>("schedule/me/week.json")
        val rooms = week.days.values.flatten().associate { it.sectionCode to it.room }

        assertEquals("405", rooms.getValue("4127"))
        assertEquals("301", rooms.values.single { it == "301" })
    }
}
