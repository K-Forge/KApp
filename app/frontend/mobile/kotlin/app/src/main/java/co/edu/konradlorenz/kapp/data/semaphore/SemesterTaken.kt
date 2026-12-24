package co.edu.konradlorenz.kapp.data.semaphore

/**
 * The semester, counted from the student's first one, in which each course is or will be taken
 * (#311). Only from what SINU gives, never guessed:
 *
 * - a passed or current course: the position of its `period` among the student's own distinct
 *   periods, so it counts the semesters actually studied, not the pensum's levels;
 * - a course ahead: the current position plus the distance from the current level to the level it
 *   is drawn at (a plan's or the pensum's); a failed course is drawn in the next period, so it
 *   gets the number of the semester in which it is repeated;
 * - a course left behind and not planned, or a past one with no `period`: no entry at all, which
 *   the screen draws without a number and in a neutral colour.
 *
 * [items] are the drawn items of [buildSemaphore], whose `level` already carries the plan.
 */
fun semesterTaken(items: List<SemaphoreItem>, period: StudentPeriod): Map<String, Int> {
    val periods = studentPeriods(items)
    fun position(p: String): Int = periods.indexOf(p) + 1
    val now = currentSemesterNumber(items)

    val result = HashMap<String, Int>()
    for (item in items) {
        val code = item.course.pensumItemCode
        val taken = item.entry?.period
        when (item.status) {
            CourseStatus.Passed, CourseStatus.InProgress -> if (taken != null) result[code] = position(taken)
            else -> if (now != null && item.level >= period.current) {
                result[code] = now + (item.level - period.current)
            }
        }
    }
    return result
}

private fun studentPeriods(items: List<SemaphoreItem>): List<String> =
    items.mapNotNull { it.entry?.period }.distinct().sorted()

/**
 * Where "now" falls in the student's own count of semesters: the semester of the courses in
 * progress, or the next one when none is. `null` when a course is in progress but SINU gives it no
 * period, since then nothing ahead can be counted without guessing.
 */
fun currentSemesterNumber(items: List<SemaphoreItem>): Int? {
    val periods = studentPeriods(items)
    val inProgress = items.filter { it.status == CourseStatus.InProgress }
    if (inProgress.isEmpty()) return periods.size + 1
    return inProgress.mapNotNull { it.entry?.period }.maxOrNull()?.let { periods.indexOf(it) + 1 }
}

/** The number of the semester that is pensum [level] for a student at [period], or `null` if unknown. */
fun semesterOfLevel(items: List<SemaphoreItem>, period: StudentPeriod, level: Int): Int? {
    if (level < period.current) return null
    return currentSemesterNumber(items)?.let { it + (level - period.current) }
}
