package co.edu.konradlorenz.kapp.ui.theme

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SemesterColorsTest {
    @Test
    fun `the text on every semester colour has 4,5 to 1 or more, in light and in dark`() {
        for (dark in listOf(false, true)) {
            SemesterColors.all(dark).forEach {
                val ratio = contrastRatio(it.fill, it.onFill)
                assertTrue("dark=$dark ${it.fill} on ${it.onFill} is $ratio", ratio >= 4.5f)
            }
        }
    }

    @Test
    fun `an unknown semester is the neutral colour and the eleventh repeats the first`() {
        assertEquals(SemesterColors.neutralLight, SemesterColors.of(null, dark = false))
        assertEquals(SemesterColors.neutralDark, SemesterColors.of(0, dark = true))
        assertEquals(SemesterColors.of(1, false), SemesterColors.of(SemesterColors.size + 1, false))
    }

    @Test
    fun `no two neighbouring semesters share a colour`() {
        for (dark in listOf(false, true)) {
            (1..SemesterColors.size).forEach {
                assertTrue(SemesterColors.of(it, dark) != SemesterColors.of(it + 1, dark))
            }
        }
    }

    @Test
    fun `semesters read as Roman numerals`() {
        assertEquals(listOf("I", "IV", "VI", "IX", "X", "XIV", "XX", "21"), listOf(1, 4, 6, 9, 10, 14, 20, 21).map(::romanSemester))
    }
}
