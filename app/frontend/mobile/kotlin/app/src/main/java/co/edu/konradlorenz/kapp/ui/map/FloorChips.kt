package co.edu.konradlorenz.kapp.ui.map

/**
 * Which floor chip to scroll to so the chosen one is in view, or null when it already is. [chosen]
 * is its index; [first] and [last] are the indexes the row shows now (last is -1 when it shows
 * none yet). [viewportEnd] and [lastEnd] say whether the last shown chip is cut at the right edge:
 * a half chip is not in view.
 */
fun floorChipToReveal(chosen: Int, first: Int, last: Int, viewportEnd: Int, lastEnd: Int?): Int? {
    if (chosen < 0) return null
    val lastWhole = if (lastEnd != null && lastEnd > viewportEnd) last - 1 else last
    return if (chosen in first..lastWhole) null else chosen
}
