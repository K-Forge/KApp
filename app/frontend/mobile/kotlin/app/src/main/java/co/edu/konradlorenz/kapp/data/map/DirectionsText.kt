package co.edu.konradlorenz.kapp.data.map

/**
 * The words of "Cómo llegar", in the app's Spanish (tú). Pure functions of the answer: the names of
 * buildings, floors, entrances and stairs are the map's and are written as it sends them, never
 * from this file. Only what the map knows is said; what it does not know is said as not known.
 */
object DirectionsText {

    /** What the room is called: its door number, or its name when the door has none. */
    fun roomLabel(destination: Destination) =
        destination.doorCode?.let { "el salón $it" } ?: destination.name

    fun step(step: DirectionStep, directions: Directions, wingName: String? = null): String = when (step) {
        is DirectionStep.WalkToBuilding -> walkToBuilding(step, directions)
        is DirectionStep.Enter -> enter(step)
        is DirectionStep.TakeVertical -> takeVertical(step)
        is DirectionStep.FindSpace -> findSpace(step, directions, wingName)
        is DirectionStep.Unknown -> "Hay un paso más que esta versión de KApp no sabe explicar."
    }

    private fun walkToBuilding(step: DirectionStep.WalkToBuilding, directions: Directions): String {
        val address = step.address?.let { ", $it" }.orEmpty()
        return "Camina hasta ${directions.destination.buildingName}$address."
    }

    private fun enter(step: DirectionStep.Enter): String {
        val floor = step.floorName?.let { " ($it)" }.orEmpty()
        return when (step.entrances.size) {
            0 -> "Entra al edificio. El mapa aún no tiene registrada su entrada."
            else -> "Entra por ${alternatives(step.entrances.map { it.name })}$floor."
        }
    }

    private fun takeVertical(step: DirectionStep.TakeVertical): String {
        val route = if (step.fromFloorName != null && step.toFloorName != null) {
            "Ve de ${step.fromFloorName} a ${step.toFloorName}."
        } else {
            "Cambia de piso."
        }
        return "$route Puedes usar: ${alternatives(step.options.map { it.name })}."
    }

    /**
     * The last step ends at the place. What the map does not know about the room is the precision's line
     * ([precision]), said once above the steps, not repeated here. [wingName] is the wing as the building
     * calls it; without it the wing's code is all there is.
     */
    private fun findSpace(step: DirectionStep.FindSpace, directions: Directions, wingName: String?): String {
        val room = roomLabel(directions.destination)
        val where = step.floorName ?: directions.destination.buildingName
        val wing = (wingName ?: step.wing?.let { "ala $it" })?.let { ", $it" }.orEmpty()
        return when (directions.precision) {
            Precision.Room -> "Busca $room en $where$wing."
            Precision.Wing -> "${room.replaceFirstChar { it.uppercase() }} está en $where$wing."
            Precision.Floor -> "${room.replaceFirstChar { it.uppercase() }} está en $where."
            Precision.Building -> "${room.replaceFirstChar { it.uppercase() }} está en ${directions.destination.buildingName}."
        }
    }

    /** How sure the route is, in one sentence the screen shows above the steps. */
    fun precision(precision: Precision) = when (precision) {
        Precision.Room -> "El salón está ubicado en el plano."
        Precision.Wing -> "Sabemos el piso y el ala, pero no el lugar exacto del salón."
        Precision.Floor -> "Sabemos el piso, pero no el lugar exacto del salón."
        Precision.Building -> "Solo sabemos el edificio, no el piso ni el lugar del salón."
    }

    /** "aprox. 4 min caminando": an estimate, and it says so. */
    fun walk(walk: Walk) = "aprox. ${walk.minutes} min caminando"

    /** The state of the "Sin escaleras" answer. [Unknown][StepFree.Unknown] is never turned into a promise. */
    fun stepFree(stepFree: StepFree) = when (stepFree) {
        StepFree.Yes -> "Se puede llegar sin escaleras."
        StepFree.No -> "Para llegar hay que usar escaleras."
        StepFree.Unknown -> "Nadie ha comprobado todavía que todo el camino sea sin escaleras."
    }

    /** Alternatives, not a checklist: "a", "a o b", "a, b o c"; "u" before a name that starts with o or ho. */
    private fun alternatives(items: List<String>): String {
        if (items.size < 2) return items.firstOrNull().orEmpty()
        val last = items.last()
        val or = if (last.lowercase().let { it.startsWith("o") || it.startsWith("ho") }) "u" else "o"
        return items.dropLast(1).joinToString(", ") + " $or " + last
    }
}
