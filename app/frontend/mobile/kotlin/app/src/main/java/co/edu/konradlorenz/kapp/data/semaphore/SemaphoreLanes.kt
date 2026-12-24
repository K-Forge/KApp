package co.edu.konradlorenz.kapp.data.semaphore

/** One line of the canvas: [to] asks for [from]. */
data class CanvasLink(val from: String, val to: String)

/** A point of the canvas, in the layout's own units (dp at zoom 1). */
data class CanvasPoint(val x: Float, val y: Float)

/**
 * Where the rows of the canvas fall. [rows] gives each course its row, which may be fractional: a
 * half row of air separates the bands. [height] is the number of rows including that air.
 */
data class LaneLayout(val rows: Map<String, Float>, val height: Float)

/**
 * Rows are chains (#311). A course follows its prerequisite on the same row, so a chain reads as
 * one line. Order of the bands: chains and single courses, then the elective slots, then the
 * pensum's last knowledge area on its own - the formation courses every pensum prints apart.
 * Deterministic: the same pensum always gives the same rows.
 *
 * Columns come from the pensum's own `level`, never from a plan, so they do not move.
 */
fun layoutLanes(pensum: Pensum): LaneLayout {
    val graph = PrerequisiteGraph(pensum.courses)
    val byCode = pensum.courses.associateBy { it.pensumItemCode }
    val seen = HashSet<String>()
    val chains = mutableListOf<List<PensumCourse>>()
    for (start in pensum.courses) {
        if (!seen.add(start.pensumItemCode)) continue
        val chain = mutableListOf(start)
        while (true) {
            val last = chain.last()
            val next = graph.opensDirectly(last.pensumItemCode)
                .map { byCode.getValue(it) }
                .sortedBy { pensum.courses.indexOf(it) }
                .firstOrNull { it.pensumItemCode !in seen && it.level > last.level } ?: break
            seen.add(next.pensumItemCode)
            chain.add(next)
        }
        chains.add(chain)
    }

    val bandArea = pensum.areas.lastOrNull()?.code
    val bands = listOf<(List<PensumCourse>) -> Boolean>(
        { it[0].area != bandArea && !it[0].isElectiveSlot },
        { it[0].isElectiveSlot },
        { it[0].area == bandArea && !it[0].isElectiveSlot },
    )
    val rows = HashMap<String, Float>()
    var base = 0f
    for (inBand in bands) {
        val lanes = mutableListOf<MutableList<IntRange>>()
        for (chain in chains.filter(inBand)) {
            val span = chain.first().level..chain.last().level
            var lane = lanes.indexOfFirst { l -> l.none { it.first <= span.last && span.first <= it.last } }
            if (lane < 0) {
                lanes.add(mutableListOf())
                lane = lanes.lastIndex
            }
            lanes[lane].add(span)
            for (c in chain) rows[c.pensumItemCode] = base + lane
        }
        if (lanes.isNotEmpty()) base += lanes.size + 0.5f
    }
    return LaneLayout(rows, base)
}

/** Every line of the canvas, one per prerequisite that is in the pensum, in the pensum's order. */
fun canvasLinks(pensum: Pensum): List<CanvasLink> {
    val graph = PrerequisiteGraph(pensum.courses)
    return pensum.courses.flatMap { c ->
        graph.requires(c.pensumItemCode).map { CanvasLink(from = it, to = c.pensumItemCode) }
    }
}

/** The measures of the canvas at zoom 1, in dp. The prototype's: a box 148 x 58. */
data class CanvasGeometry(
    val boxWidth: Float = 148f,
    val boxHeight: Float = 58f,
    val columnStep: Float = 196f,
    val rowStep: Float = 80f,
    val margin: Float = 20f,
    /** How far before the next box the elbow turns, in the gap between columns. */
    val elbowBefore: Float = 24f,
) {
    fun left(level: Int): Float = (level - 1) * columnStep + margin
    fun top(row: Float): Float = row * rowStep + margin
    fun width(levels: Int): Float = levels * columnStep
    fun height(layout: LaneLayout): Float = layout.height * rowStep

    /**
     * The line from the right edge of [from] to the left edge of [to]: out, down or up inside the
     * gap before the target's column, then in. Both are given as column (level) and row.
     */
    fun elbow(fromLevel: Int, fromRow: Float, toLevel: Int, toRow: Float): List<CanvasPoint> {
        val x1 = left(fromLevel) + boxWidth
        val y1 = top(fromRow) + boxHeight / 2
        val x2 = left(toLevel)
        val y2 = top(toRow) + boxHeight / 2
        val turn = x2 - elbowBefore
        return listOf(CanvasPoint(x1, y1), CanvasPoint(turn, y1), CanvasPoint(turn, y2), CanvasPoint(x2, y2))
    }
}
