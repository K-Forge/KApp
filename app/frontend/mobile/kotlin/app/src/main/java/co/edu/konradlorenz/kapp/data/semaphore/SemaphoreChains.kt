package co.edu.konradlorenz.kapp.data.semaphore

/**
 * The prerequisite graph of a pensum, for the canvas (#311). Everything is read from the pensum's
 * own `prerequisites`: no course code or name is written in the client. A prerequisite that is not
 * in the pensum is ignored, and a cycle in the data is survived, never looped on.
 */
class PrerequisiteGraph(courses: List<PensumCourse>) {
    private val codes = courses.map { it.pensumItemCode }.toSet()
    private val before: Map<String, List<String>> = courses.associate { course ->
        course.pensumItemCode to course.prerequisites.filter { it in codes && it != course.pensumItemCode }.distinct()
    }
    private val after: Map<String, List<String>> = buildMap {
        for ((code, requires) in before) for (r in requires) put(r, getOrDefault(r, emptyList()) + code)
    }

    /** The courses [code] asks for directly. */
    fun requires(code: String): List<String> = before[code].orEmpty()

    /** The courses that ask for [code] directly. */
    fun opensDirectly(code: String): List<String> = after[code].orEmpty()

    /** Everything that must come before [code], each once, never [code] itself. */
    fun upstream(code: String): Set<String> = reach(code, before)

    /** Everything [code] leads to, each once, never [code] itself. */
    fun downstream(code: String): Set<String> = reach(code, after)

    /** "Abre N materias": how many courses come after [code], counting each once. */
    fun opens(code: String): Int = downstream(code).size

    /** The chain to light up when [code] is tapped: itself, what it needs and what it opens. */
    fun chain(code: String): Set<String> = upstream(code) + downstream(code) + code

    private fun reach(start: String, edges: Map<String, List<String>>): Set<String> {
        val seen = LinkedHashSet<String>()
        val pending = ArrayDeque(edges[start].orEmpty())
        while (pending.isNotEmpty()) {
            val next = pending.removeFirst()
            if (next != start && seen.add(next)) pending.addAll(edges[next].orEmpty())
        }
        return seen
    }
}
