package co.edu.konradlorenz.kapp.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance

/** A box colour and the colour of the text on it. */
data class SemesterColour(val fill: Color, val onFill: Color)

/**
 * The colour of each semester on the semáforo canvas (#311): ten that repeat after the tenth, and
 * a neutral one for a course whose semester is not known. Pink is not among them, since it means
 * "you can touch this". Every pair has 4.5:1 or more between its text and its fill, in the light
 * and in the dark set, and `SemesterColorsTest` checks it.
 */
object SemesterColors {
    private val light = listOf(
        0xFF2F72A6 to 0xFFFFFFFF, 0xFF5B5B63 to 0xFFFFFFFF, 0xFFF2E9D8 to 0xFF1C1420,
        0xFF237A68 to 0xFFFFFFFF, 0xFF8A4FB0 to 0xFFFFFFFF, 0xFF5A2FC2 to 0xFFFFFFFF,
        0xFFE08A2E to 0xFF1C1420, 0xFFC9D329 to 0xFF1C1420, 0xFF8CC4EE to 0xFF1C1420,
        0xFFC9A6F2 to 0xFF1C1420,
    ).map(::pair)

    private val dark = listOf(
        0xFF5B9BD5 to 0xFF0F1A24, 0xFF9A9AA6 to 0xFF14141A, 0xFFD9CFBA to 0xFF1C1420,
        0xFF4FB89F to 0xFF0B1F1A, 0xFFB98AD9 to 0xFF1C1126, 0xFF9B82EE to 0xFF120A2A,
        0xFFE8A24F to 0xFF1C1420, 0xFFC9D329 to 0xFF1C1420, 0xFF8CC4EE to 0xFF0F1A24,
        0xFFC9A6F2 to 0xFF1C1126,
    ).map(::pair)

    val neutralLight = SemesterColour(Color(0xFFE7E2EA), Color(0xFF1C1420))
    val neutralDark = SemesterColour(Color(0xFF3A3340), Color(0xFFF1EBF4))

    /** How many distinct colours there are before they repeat. */
    val size: Int get() = light.size

    /** The colour of [semester] (1 is the first); `null`, or less than 1, is the neutral one. */
    fun of(semester: Int?, dark: Boolean): SemesterColour {
        if (semester == null || semester < 1) return if (dark) neutralDark else neutralLight
        val set = if (dark) this.dark else light
        return set[(semester - 1) % set.size]
    }

    /** Every pair, for the tests. */
    fun all(dark: Boolean): List<SemesterColour> =
        (if (dark) this.dark else light) + (if (dark) neutralDark else neutralLight)

    private fun pair(p: Pair<Long, Long>) = SemesterColour(Color(p.first), Color(p.second))
}

/** WCAG contrast ratio between two colours, 1 to 21. */
fun contrastRatio(a: Color, b: Color): Float {
    val hi = maxOf(a.luminance(), b.luminance())
    val lo = minOf(a.luminance(), b.luminance())
    return (hi + 0.05f) / (lo + 0.05f)
}

/** A semester as a Roman numeral, as the pensum prints it; beyond the twentieth, the number. */
fun romanSemester(n: Int): String = when {
    n < 1 || n > 20 -> n.toString()
    else -> buildString {
        var rest = n
        for ((value, symbol) in listOf(10 to "X", 9 to "IX", 5 to "V", 4 to "IV", 1 to "I")) {
            while (rest >= value) { append(symbol); rest -= value }
        }
    }
}
