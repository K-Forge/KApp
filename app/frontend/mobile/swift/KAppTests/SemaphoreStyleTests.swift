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
}
