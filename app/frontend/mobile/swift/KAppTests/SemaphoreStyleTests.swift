import XCTest
@testable import KApp

final class SemaphoreStyleTests: XCTestCase {
    private let all: [DrawnStatus] = [.passed, .inProgress, .eligible, .blocked, .failed, .postponed, .unknown]

    func testTheTextOnEveryFilledStatusReadsInLightAndInDark() {
        for dark in [false, true] {
            for status in all {
                guard let pair = SemaphoreStyle.filled(status, dark: dark) else { continue }
                XCTAssertGreaterThanOrEqual(contrastRatio(pair.fill, pair.text), 4.5, "\(status) dark=\(dark)")
            }
        }
    }

    func testEveryStatusHasItsOwnWordSoColourIsNeverTheOnlyMeaning() {
        XCTAssertEqual(Set(all.map(SemaphoreStyle.label)).count, all.count)
    }

    func testOnlyPassedInProgressAndFailedAreFilled() {
        XCTAssertEqual(all.filter { SemaphoreStyle.filled($0, dark: false) != nil }, [.passed, .inProgress, .failed])
    }

    func testAPassedAndAFailedCourseCarryAGlyphToo() {
        XCTAssertNotNil(SemaphoreStyle.glyph(.passed))
        XCTAssertNotNil(SemaphoreStyle.glyph(.failed))
        XCTAssertNil(SemaphoreStyle.glyph(.eligible))
    }

    func testVoiceOverReadsTheNameStatusCreditsAndSemesterButNeverTheItemCode() {
        let course = PensumCourse(
            pensumItemCode: "item-9", sinuCode: "17070", name: "Cálculo II", level: 2, credits: 3, weeklyHours: 4,
            totalHours: 64, area: "A", isElectiveSlot: false, prerequisites: []
        )
        let item = SemaphoreItem(
            course: course, entry: nil, status: .eligible, level: 2, movedFrom: nil, chosenElective: nil, areaColor: nil
        )
        XCTAssertEqual(SemaphoreStyle.accessibilityLabel(item, semester: 4), "Cálculo II, Puedes tomarla, 3 créditos, semestre IV")
        XCTAssertEqual(SemaphoreStyle.accessibilityLabel(item, semester: nil), "Cálculo II, Puedes tomarla, 3 créditos")
        XCTAssertFalse(SemaphoreStyle.accessibilityLabel(item, semester: 4).contains("item-9"))
    }

    private func item(status: DrawnStatus, sinuStatus: String?) -> SemaphoreItem {
        SemaphoreItem(
            course: fixtureCourse("a", 1),
            entry: StudentProgressCourse(
                pensumItemCode: "a", status: "CONVALIDADA", sinuStatus: sinuStatus, period: nil, grade: nil,
                resolvedSinuCode: nil, resolvedName: nil
            ),
            status: status, level: 1, movedFrom: nil, chosenElective: nil, areaColor: nil
        )
    }

    func testAStatusThisBuildDoesNotKnowIsSaidAsSinuWroteIt() {
        XCTAssertEqual(SemaphoreStyle.text(item(status: .unknown, sinuStatus: "CONVALIDADA")), "CONVALIDADA")
        XCTAssertTrue(SemaphoreStyle.accessibilityLabel(item(status: .unknown, sinuStatus: "CONVALIDADA"), semester: nil).contains("CONVALIDADA"))
    }

    func testWithNoTextFromSinuAnUnknownStatusSaysOtroEstado() {
        XCTAssertEqual(SemaphoreStyle.text(item(status: .unknown, sinuStatus: nil)), "Otro estado")
        XCTAssertEqual(SemaphoreStyle.text(item(status: .unknown, sinuStatus: "")), "Otro estado")
    }

    func testAKnownStatusIgnoresSinuText() {
        XCTAssertEqual(SemaphoreStyle.text(item(status: .passed, sinuStatus: "APROBADA")), "Aprobada")
    }

    func testEveryStatusHasItsOwnSymbolInTheList() {
        XCTAssertEqual(Set(all.map(SemaphoreStyle.listSymbol)).count, all.count)
    }

    func testOneCreditIsSingular() {
        XCTAssertEqual(SemaphoreStyle.credits(1), "1 crédito")
        XCTAssertEqual(SemaphoreStyle.credits(0), "0 créditos")
        XCTAssertEqual(SemaphoreStyle.credits(3), "3 créditos")
    }

    func testVoiceOverSaysOneCreditInTheSingular() {
        let course = PensumCourse(
            pensumItemCode: "i", sinuCode: nil, name: "Cátedra", level: 1, credits: 1, weeklyHours: 1,
            totalHours: 16, area: "A", isElectiveSlot: false, prerequisites: []
        )
        let item = SemaphoreItem(
            course: course, entry: nil, status: .passed, level: 1, movedFrom: nil, chosenElective: nil, areaColor: nil
        )
        XCTAssertEqual(SemaphoreStyle.accessibilityLabel(item, semester: nil), "Cátedra, Aprobada, 1 crédito")
    }
}
