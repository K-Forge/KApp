import XCTest
@testable import KApp

final class CourseDetailTests: XCTestCase {

    private func item(
        weeklyHours: Double = 4, entry: StudentProgressCourse? = nil, slot: Bool = false, status: DrawnStatus = .passed
    ) -> SemaphoreItem {
        SemaphoreItem(
            course: PensumCourse(
                pensumItemCode: "item-1", sinuCode: "17070", name: "Cálculo II", level: 2, credits: 3,
                weeklyHours: weeklyHours, totalHours: Int(weeklyHours * 16), area: "BAS", isElectiveSlot: slot, prerequisites: []
            ),
            entry: entry, status: status, level: 2, movedFrom: nil, chosenElective: nil, areaColor: nil
        )
    }

    private func entry(
        sinu: String? = "APROBADA", period: String? = "20262", grade: Int? = 41, resolved: String? = nil
    ) -> StudentProgressCourse {
        StudentProgressCourse(
            pensumItemCode: "item-1", status: "PASSED", sinuStatus: sinu, period: period, grade: grade,
            resolvedSinuCode: resolved.map { _ in "99001" }, resolvedName: resolved
        )
    }

    private let areas = [PensumArea(code: "BAS", name: "Ciencias básicas", color: "#336699", credits: 40)]

    func testThePeriodReadsAsYearAndSemesterAndAnythingElseAsItCame() {
        XCTAssertEqual(CourseDetail.period("20262"), "2026-2")
        XCTAssertEqual(CourseDetail.period("20251"), "2025-1")
        XCTAssertEqual(CourseDetail.period("2026-3"), "2026-3")
        XCTAssertEqual(CourseDetail.period("20263"), "20263")
    }

    func testTheGradeOnTheZeroToFiftyScaleReadsWithAComma() {
        XCTAssertEqual(CourseDetail.grade(41), "4,1")
        XCTAssertEqual(CourseDetail.grade(30), "3,0")
        XCTAssertEqual(CourseDetail.grade(0), "0,0")
        XCTAssertEqual(CourseDetail.grade(50), "5,0")
    }

    func testWeeklyHoursAreADecimalSoAHalfIsNotLost() {
        XCTAssertEqual(CourseDetail.hours(4), "4")
        XCTAssertEqual(CourseDetail.hours(4.5), "4,5")
        XCTAssertEqual(CourseDetail.hours(1.5), "1,5")
    }

    func testATakenCourseSaysEverythingSinuGives() {
        let rows = CourseDetail.rows(item(entry: entry()), areas: areas)
        XCTAssertEqual(rows.map(\.label), ["Estado en SINU", "Periodo", "Nota", "Créditos", "Horas por semana", "Área"])
        XCTAssertEqual(rows.map(\.value), ["APROBADA", "2026-2", "4,1", "3", "4", "Ciencias básicas"])
    }

    func testWhatSinuDoesNotGiveIsLeftOutNotMadeUp() {
        let rows = CourseDetail.rows(item(entry: nil, status: .eligible), areas: [])
        XCTAssertEqual(rows.map(\.label), ["Créditos", "Horas por semana"], "no status, period, grade or unknown area")
        let noGrade = CourseDetail.rows(item(entry: entry(grade: nil)), areas: areas)
        XCTAssertFalse(noGrade.map(\.label).contains("Nota"))
    }

    func testTheSlotIsNamedOnlyOnceSinuFilledIt() {
        XCTAssertFalse(CourseDetail.rows(item(entry: entry(), slot: true), areas: areas).map(\.label).contains("Espacio de electiva"))
        let filled = CourseDetail.rows(item(entry: entry(resolved: "Ética aplicada"), slot: true), areas: areas)
        XCTAssertEqual(filled.last, DetailRow(label: "Espacio de electiva", value: "Cálculo II"))
    }

    func testTheNoteSaysTheGradeAndStatusAreSinus() {
        XCTAssertEqual(CourseDetail.fromSinu, "El estado y la nota vienen de SINU. KApp no los cambia.")
    }
}
