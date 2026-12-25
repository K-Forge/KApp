package co.edu.konradlorenz.kapp.data.map

/**
 * What the directions screen writes for an answer, as plain text in the order it is shown. Pure, so
 * what the screen promises is tested: it never says there is a way without stairs unless the map said
 * so, and an unknown precision or kind is said as not known.
 */
data class DirectionsLines(
    /** How exactly the map knows the room. */
    val precision: String,
    /** The steps, in order, with the walk's estimate on the one that walks. */
    val steps: List<String>,
    /** The answer about stairs, or `null` when nothing was asked and the map has nothing to tell. */
    val stepFree: String?,
)

/**
 * [stepFreeAsked] is the "Sin escaleras" switch. With it off an unknown answer is not mentioned, because
 * nothing was asked; with it on, `UNKNOWN` is said out loud, and so is any answer the map gave.
 */
fun Directions.lines(stepFreeAsked: Boolean): DirectionsLines = DirectionsLines(
    precision = DirectionsText.precision(precision),
    steps = steps.map { step ->
        val sentence = DirectionsText.step(step, this)
        if (step is DirectionStep.WalkToBuilding && walk != null) "$sentence Tarda ${DirectionsText.walk(walk)} (estimado)." else sentence
    },
    stepFree = if (stepFreeAsked || stepFree != StepFree.Unknown) DirectionsText.stepFree(stepFree) else null,
)
