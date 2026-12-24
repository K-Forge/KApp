package co.edu.konradlorenz.kapp.data.semaphore

/** What tapping a course with a semester chosen in Planear does (#311). */
sealed interface PaintOutcome {
    /** It already is in that semester: nothing to write. */
    data object Same : PaintOutcome

    /** A course that is passed, in progress or failed does not move; the app says why. */
    data class Refused(val status: CourseStatus) : PaintOutcome

    /** One write: the course goes to pensum level [level]. */
    data class Place(val level: Int) : PaintOutcome
}

/** What painting [item] with pensum level [level] means. Only what is still ahead moves. */
fun paintOutcome(item: SemaphoreItem, level: Int): PaintOutcome = when {
    !item.status.plannable -> PaintOutcome.Refused(item.status)
    item.level == level -> PaintOutcome.Same
    else -> PaintOutcome.Place(level)
}

/**
 * The lines a plan leaves in the wrong order: a course taken before, or in the same semester as,
 * a prerequisite that is not passed yet. It warns, and the server's rules decide.
 *
 * Only a link where the student moved one end counts, so the pensum as published never warns by
 * itself. A passed prerequisite is never wrong. One in progress is at the student's current
 * level, whatever level the pensum gives it. Levels are the ones drawn, plan included.
 */
fun orderWarnings(items: List<SemaphoreItem>, links: List<CanvasLink>, period: StudentPeriod): List<CanvasLink> {
    val byCode = items.associateBy { it.course.pensumItemCode }
    fun moved(i: SemaphoreItem) = i.status.plannable && i.movedFrom != null
    return links.filter { link ->
        val first = byCode[link.from] ?: return@filter false
        val then = byCode[link.to] ?: return@filter false
        val firstLevel = when (first.status) {
            CourseStatus.Passed -> return@filter false
            CourseStatus.InProgress -> period.current
            else -> first.level
        }
        then.status.plannable && (moved(first) || moved(then)) && firstLevel >= then.level
    }
}

/** What to tell after [code] was placed, if the placement left a line in the wrong order. */
sealed interface OrderNotice {
    /** [first] has to come before the course just placed. */
    data class GoesFirst(val first: SemaphoreItem) : OrderNotice

    /** The course just placed is a prerequisite of [dependent], which now comes before it. */
    data class TooEarly(val dependent: SemaphoreItem) : OrderNotice
}

fun orderNotice(code: String, items: List<SemaphoreItem>, warnings: List<CanvasLink>): OrderNotice? {
    val byCode = items.associateBy { it.course.pensumItemCode }
    warnings.firstOrNull { it.to == code }?.let { link -> byCode[link.from]?.let { return OrderNotice.GoesFirst(it) } }
    warnings.firstOrNull { it.from == code }?.let { link -> byCode[link.to]?.let { return OrderNotice.TooEarly(it) } }
    return null
}
