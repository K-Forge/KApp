package co.edu.konradlorenz.kapp.ui.map

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class FloorChipsTest {
    @Test
    fun `a chosen floor already in view is left alone`() {
        assertNull(floorChipToReveal(chosen = 2, first = 0, last = 4, viewportEnd = 1000, lastEnd = 960))
    }

    @Test
    fun `a chosen floor past the right edge is scrolled to`() {
        assertEquals(7, floorChipToReveal(chosen = 7, first = 0, last = 4, viewportEnd = 1000, lastEnd = 960))
    }

    @Test
    fun `a chosen floor before the first one shown is scrolled to`() {
        assertEquals(1, floorChipToReveal(chosen = 1, first = 3, last = 7, viewportEnd = 1000, lastEnd = 990))
    }

    @Test
    fun `a chip cut at the right edge is not in view`() {
        assertEquals(4, floorChipToReveal(chosen = 4, first = 0, last = 4, viewportEnd = 1000, lastEnd = 1040))
    }

    @Test
    fun `nothing is chosen, nothing moves`() {
        assertNull(floorChipToReveal(chosen = -1, first = 0, last = 4, viewportEnd = 1000, lastEnd = 960))
    }

    @Test
    fun `before the row has laid out the chosen floor is scrolled to`() {
        assertEquals(3, floorChipToReveal(chosen = 3, first = 0, last = -1, viewportEnd = 0, lastEnd = null))
    }
}
