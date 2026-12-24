package co.edu.konradlorenz.kapp.ui.home

import co.edu.konradlorenz.kapp.data.schedule.ClassOccurrence
import co.edu.konradlorenz.kapp.data.schedule.dayPlan
import java.time.LocalDate
import java.time.LocalTime

private fun sampleClass(name: String, start: String, end: String, room: String?, color: String) = ClassOccurrence(
    sectionCode = "S-$start",
    sinuCode = "0",
    pensumItemCode = null,
    courseName = name,
    group = "1",
    professor = "Docente",
    startTime = start,
    endTime = end,
    blocks = 2,
    sede = "Sede Principal",
    buildingCode = "EC",
    room = room,
    color = "#539392",
)

/**
 * The state the mockups are drawn with.
 *
 * Pepe is the student every artboard in docs/design/mobile/ uses, and the numbers are the ones on
 * HomeAndroid.dc.html: 112 credits of 142, a semester 8 that is 78.9% done. The day and the
 * semester are what the screen shows until there are repositories behind them; the previews render
 * all of it. The programme is the student example's in user.openapi.yaml.
 */
val SampleHomeUiState = HomeUiState(
    student = student("Pepe Pérez").copy(programme = "Ingeniería de Sistemas"),
    day = DayState.Classes(
        dayPlan(
            listOf(
                sampleClass("Bases de Datos", "08:00", "10:00", "401", ""),
                sampleClass("Arquitectura de SW", "11:00", "13:00", "302", ""),
                sampleClass("Redes II", "14:00", "16:00", null, ""),
            ),
            LocalTime.of(7, 35),
        ),
        building = "Bloque B",
    ),
    upcoming = UpcomingState.Day(LocalDate.of(2026, 12, 22), "07:00", 2, tomorrow = true),
    semester = SemesterState.Ready(
        level = 8,
        coursesInProgress = 5,
        creditsPassed = 112,
        creditsInProgress = 15,
        creditsRemaining = 15,
        totalCredits = 142,
        percentComplete = 78.9,
    ),
)
