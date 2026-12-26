package co.edu.konradlorenz.kapp.ui.navigation

import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TabSizingTest {
    // A name 7 dp per letter at its size, which is what labelMedium comes to at 12 sp, a little over.
    private fun width(letters: Int, scale: Float) = { factor: Float -> (letters * 7 * scale * factor).dp }
    private val barWidths = listOf(320, 360, 411).map { (it - 28).dp }

    @Test
    fun `at font 1_0 the longest name fits whole with the others at 44 dp or more`() {
        for (bar in barWidths) {
            val s = tabSizing(bar, 5, width(8, 1f)) // "Semáforo"
            assertEquals(1f, s.factor, 0f)
            assertTrue(s.slot >= 44.dp)
            assertTrue(width(8, 1f)(1f) + 44.dp <= bar - 8.dp - s.slot * 4)
        }
    }

    @Test
    fun `at 411 dp nothing has to give`() {
        val s = tabSizing(383.dp, 5, width(8, 1f))
        assertEquals(48.dp, s.slot)
    }

    @Test
    fun `with large text the name shrinks before it hides`() {
        val s = tabSizing(292.dp, 5, width(8, 1.2f))
        assertEquals(44.dp, s.slot)
        assertTrue(s.factor < 1f && s.factor >= 0.7f)
        assertTrue(width(8, 1.2f)(s.factor) + 44.dp <= 292.dp - 8.dp - 44.dp * 4)
    }

    @Test
    fun `a bar with one tab has all the room`() {
        assertEquals(1f, tabSizing(292.dp, 1, width(8, 1.2f)).factor, 0f)
    }
}
