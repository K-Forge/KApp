package co.edu.konradlorenz.kapp.data.schedule

import org.junit.Assert.assertEquals
import org.junit.Test

class MapRoomNameTest {
    @Test
    fun `a code from SINU shows the name the map gives`() {
        assertEquals("Sala de cómputo 1", mapRoomName("P2-SALA-COMPUTO-1", "Sala de cómputo 1"))
    }

    @Test
    fun `a plain door number stays as it is, and so does a room the map does not name`() {
        assertEquals(null, mapRoomName("405", "Salón 405"))
        assertEquals(null, mapRoomName("P2-SALA-COMPUTO-1", null))
        assertEquals(null, mapRoomName("P2-SALA-COMPUTO-1", "  "))
        assertEquals(null, mapRoomName("P2-SALA", "p2-sala"))
    }
}
