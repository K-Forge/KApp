package co.edu.konradlorenz.kapp.data.semaphore

internal fun fixtureCourse(
    code: String,
    level: Int,
    requires: List<String> = emptyList(),
    area: String = "A",
    elective: Boolean = false,
) = PensumCourse(
    pensumItemCode = code, sinuCode = code, name = "Course $code", level = level, credits = 3,
    weeklyHours = 4.0, totalHours = 64, area = area, isElectiveSlot = elective, prerequisites = requires,
)

internal fun fixturePensum(vararg courses: PensumCourse, levels: Int = 6) = Pensum(
    pensumCode = "T", programCode = "P", programName = "Test", totalCredits = 99, levels = levels,
    areas = listOf(PensumArea("A", "Main", "#000000", 0), PensumArea("Z", "Formation", "#000000", 0)),
    courses = courses.toList(),
)
