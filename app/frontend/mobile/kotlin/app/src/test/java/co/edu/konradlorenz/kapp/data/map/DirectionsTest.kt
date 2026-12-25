package co.edu.konradlorenz.kapp.data.map

import co.edu.konradlorenz.kapp.data.network.KAppApi
import kotlinx.coroutines.runBlocking
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response
import java.io.IOException

/** Directions (#301, part 1): the answer is read as it comes, whatever it adds, and every way a read can end is its own answer. */
class DirectionsTest {

    private fun parse(json: String) = KAppApi.json.decodeFromString<DirectionsDto>(json).toDirections()

    private val wing = """
        {"destination": {"spaceCode": "405", "doorCode": "405", "name": "Aula 405", "buildingCode": "EC", "buildingName": "Edificio Central",
          "buildingAddress": "Cra. 9 Bis # 62-43", "floorCode": "P4", "floorName": "Piso 4", "floorLevel": 4, "wing": "C"},
         "precision": "WING",
         "walk": {"metres": 120, "minutes": 4},
         "steps": [
           {"kind": "WALK_TO_BUILDING", "fromBuildingCode": "BI", "buildingCode": "EC", "address": "Cra. 9 Bis # 62-43"},
           {"kind": "ENTER", "buildingCode": "EC", "floorCode": "P1", "floorName": "Piso 1", "entrances": [{"spaceCode": "N", "name": "Entrada norte"}, {"spaceCode": "S", "name": "Entrada sur"}]},
           {"kind": "TAKE_VERTICAL", "fromFloorCode": "P1", "fromFloorName": "Piso 1", "toFloorCode": "P4", "toFloorName": "Piso 4",
            "options": [{"verticalCode": "A", "typeCode": "ELEVATOR", "name": "Ascensor central", "fromSpaceCode": "a", "toSpaceCode": "b"},
                        {"verticalCode": "B", "typeCode": "STAIRS", "name": "Escalera principal", "fromSpaceCode": "a", "toSpaceCode": "b"}]},
           {"kind": "FIND_SPACE", "spaceCode": "405", "floorCode": "P4", "wing": "C"}],
         "stepFree": "UNKNOWN", "somethingNew": 1}
    """.trimIndent()

    @Test
    fun `the whole answer is read, and what the contract adds later is ignored`() {
        val directions = parse(wing)

        assertEquals(Precision.Wing, directions.precision)
        assertEquals(StepFree.Unknown, directions.stepFree)
        assertEquals(Walk(120, 4), directions.walk)
        assertEquals("Edificio Central", directions.destination.buildingName)
        assertEquals(4, directions.steps.size)
    }

    @Test
    fun `every step is written in Spanish with the map's own names`() {
        val directions = parse(wing)
        val text = directions.steps.map { DirectionsText.step(it, directions) }

        assertEquals("Camina hasta Edificio Central, Cra. 9 Bis # 62-43.", text[0])
        assertEquals("Entra por Entrada norte o Entrada sur (Piso 1).", text[1])
        assertEquals("Ve de Piso 1 a Piso 4. Puedes usar: Ascensor central o Escalera principal.", text[2])
        assertEquals("El salón 405 está en Piso 4, ala C.", text[3])
    }

    @Test
    fun `an entrance the map has not recorded is said, not invented`() {
        val directions = parse(wing)
        val text = DirectionsText.step(DirectionStep.Enter("Piso 1", emptyList()), directions)

        assertEquals("Entra al edificio. El mapa aún no tiene registrada su entrada.", text)
    }

    @Test
    fun `alternatives take u before a name that starts with o`() {
        val directions = parse(wing)
        val step = DirectionStep.Enter(null, listOf(Entrance("Entrada norte"), Entrance("Oriental"), Entrance("Hall")))

        assertEquals("Entra por Entrada norte, Oriental o Hall.", DirectionsText.step(step, directions))
        assertEquals("Entra por Entrada norte u Oriental.", DirectionsText.step(DirectionStep.Enter(null, listOf(Entrance("Entrada norte"), Entrance("Oriental"))), directions))
        assertEquals("Entra por Entrada norte u Hotel.", DirectionsText.step(DirectionStep.Enter(null, listOf(Entrance("Entrada norte"), Entrance("Hotel"))), directions))
    }

    @Test
    fun `a trip with one lift names only it`() {
        val directions = parse(wing)
        val step = DirectionStep.TakeVertical("Piso 1", "Piso 4", listOf(VerticalOption("ELEVATOR", "Ascensor")))

        assertEquals("Ve de Piso 1 a Piso 4. Puedes usar: Ascensor.", DirectionsText.step(step, directions))
    }

    @Test
    fun `each precision says what the map knows and no more`() {
        val base = parse(wing)
        fun find(precision: Precision, wing: String?, floor: String?) =
            DirectionsText.step(DirectionStep.FindSpace(floor, wing), base.copy(precision = precision))

        assertEquals("Busca el salón 405 en Piso 4, ala C.", find(Precision.Room, "C", "Piso 4"))
        assertEquals("El salón 405 está en Piso 4, ala C.", find(Precision.Wing, "C", "Piso 4"))
        assertEquals("El salón 405 está en Piso 4.", find(Precision.Floor, null, "Piso 4"))
        assertEquals("El salón 405 está en Edificio Central.", find(Precision.Building, null, null))
        Precision.entries.forEach { assertTrue(DirectionsText.precision(it).isNotBlank()) }
    }

    @Test
    fun `the wing is named as the building calls it, and by its code only without a name`() {
        val base = parse(wing)
        val step = DirectionStep.FindSpace("Piso 4", "C")

        assertEquals("El salón 405 está en Piso 4, Ala central.", DirectionsText.step(step, base, wingName = "Ala central"))
        assertEquals("El salón 405 está en Piso 4, ala C.", DirectionsText.step(step, base))
        assertEquals("Busca el salón 405 en Piso 4, Ala central.", DirectionsText.step(step, base.copy(precision = Precision.Room), "Ala central"))
    }

    @Test
    fun `a room without a door number is called by its name`() {
        val base = parse(wing)
        val noDoor = base.copy(destination = base.destination.copy(doorCode = null, name = "Sala de cómputo 1"))

        assertEquals("Busca Sala de cómputo 1 en Piso 4.", DirectionsText.step(DirectionStep.FindSpace("Piso 4", null), noDoor.copy(precision = Precision.Room)))
        assertEquals("Sala de cómputo 1 está en Piso 4.", DirectionsText.step(DirectionStep.FindSpace("Piso 4", null), noDoor.copy(precision = Precision.Floor)))
    }

    @Test
    fun `the walk is an estimate and says so`() {
        assertEquals("aprox. 4 min caminando", DirectionsText.walk(Walk(120, 4)))
    }

    @Test
    fun `step free unknown is never a promise`() {
        assertEquals("Nadie ha comprobado todavía que todo el camino sea sin escaleras.", DirectionsText.stepFree(StepFree.Unknown))
        assertEquals("Se puede llegar sin escaleras.", DirectionsText.stepFree(StepFree.Yes))
        assertEquals("Para llegar hay que usar escaleras.", DirectionsText.stepFree(StepFree.No))
    }

    @Test
    fun `a kind this version does not know breaks nothing`() {
        val directions = parse(wing.replace("TAKE_VERTICAL", "CROSS_BRIDGE"))

        val unknown = directions.steps[2] as DirectionStep.Unknown
        assertEquals("CROSS_BRIDGE", unknown.kind)
        assertEquals("Hay un paso más que esta versión de KApp no sabe explicar.", DirectionsText.step(unknown, directions))
    }

    @Test
    fun `a precision or step free it does not know is read as the least the map claims`() {
        val directions = parse(wing.replace("\"WING\"", "\"POINT\"").replace("\"UNKNOWN\"", "\"MAYBE\""))

        assertEquals(Precision.Building, directions.precision)
        assertEquals(StepFree.Unknown, directions.stepFree)
    }

    @Test
    fun `step free yes and no are read`() {
        assertEquals(StepFree.Yes, parse(wing.replace("\"UNKNOWN\"", "\"YES\"")).stepFree)
        assertEquals(StepFree.No, parse(wing.replace("\"UNKNOWN\"", "\"NO\"")).stepFree)
    }

    @Test
    fun `every precision of the contract is read`() {
        assertEquals(Precision.Room, parse(wing.replace("\"WING\"", "\"ROOM\"")).precision)
        assertEquals(Precision.Floor, parse(wing.replace("\"WING\"", "\"FLOOR\"")).precision)
        assertEquals(Precision.Building, parse(wing.replace("\"WING\"", "\"BUILDING\"")).precision)
    }

    @Test
    fun `a destination with no walk and no door number is read`() {
        val directions = parse(
            """{"destination": {"spaceCode": "302", "name": "Laboratorio", "buildingCode": "A", "buildingName": "Bloque A"},
                "precision": "BUILDING", "steps": [{"kind": "FIND_SPACE", "spaceCode": "302"}], "stepFree": "UNKNOWN"}""",
        )

        assertNull(directions.walk)
        assertNull(directions.destination.doorCode)
        assertNull(directions.destination.floorName)
        assertEquals(DirectionStep.FindSpace(null, null), directions.steps.single())
    }

    @Test
    fun `a blank address is no address`() {
        val directions = parse(wing.replace("\"Cra. 9 Bis # 62-43\"", "\" \""))

        assertNull(directions.destination.address)
        assertEquals("Camina hasta Edificio Central.", DirectionsText.step(directions.steps[0], directions))
    }

    private class Fake(private val answer: () -> DirectionsDto) : DirectionsApi {
        var last: List<Any?> = emptyList()
        override suspend fun directions(to: String, toBuilding: String, fromBuilding: String?, from: String?, stepFree: Boolean): DirectionsDto {
            last = listOf(to, toBuilding, fromBuilding, from, stepFree)
            return answer()
        }
    }

    private fun http(code: Int) = HttpException(Response.error<Any>(code, "{}".toResponseBody()))

    private fun outcome(failure: Exception): DirectionsOutcome = runBlocking {
        DirectionsLoader(Fake { throw failure }).load("405", "EC")
    }

    @Test
    fun `the loader asks the map with what the caller gave it`() = runBlocking {
        val api = Fake { KAppApi.json.decodeFromString(wing) }

        val result = DirectionsLoader(api).load("405", "EC", fromBuilding = "BI", stepFree = true)

        assertTrue(result is DirectionsOutcome.Found)
        assertEquals(listOf<Any?>("405", "EC", "BI", null, true), api.last)
    }

    @Test
    fun `each way the read can end is its own answer`() {
        assertEquals(DirectionsOutcome.NotOnMap, outcome(http(404)))
        assertEquals(DirectionsOutcome.Failed, outcome(http(500)))
        assertEquals(DirectionsOutcome.Failed, outcome(http(403)))
        assertEquals(DirectionsOutcome.Offline, outcome(IOException("no network")))
        assertEquals(DirectionsOutcome.Failed, outcome(IllegalStateException("bad json")))
        assertFalse(outcome(IOException()) is DirectionsOutcome.Found)
    }
}
