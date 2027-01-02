import XCTest
@testable import KApp

/// The K acts out what was read, and nothing when nothing was.
final class KMarkTests: XCTestCase {
    private let lesson = ScheduleFixtures.occurrence(room: "405", start: "08:00", end: "10:00", course: "BASES DE DATOS")

    func testEachStateOfNowHasItsMood() {
        let fair = NowEvent(name: "Feria de clubes", startMinute: 780, endMinute: 930, place: nil)
        XCTAssertEqual(KMood(.unknown), .still)
        XCTAssertEqual(KMood(.startingSoon(lesson, startsIn: 20, leaveIn: nil, walkMinutes: nil, progress: 0.3, event: nil)), .leaving)
        XCTAssertEqual(KMood(.inClass(lesson, minutesLeft: 40, progress: 0.7, event: nil, next: nil)), .inClass)
        XCTAssertEqual(KMood(.inEvent(fair, minutesLeft: 40, progress: 0.7, next: nil)), .event)
        XCTAssertEqual(KMood(.free(next: lesson, freeMinutes: 90)), .free)
        XCTAssertEqual(KMood(.doneForToday(next: nil)), .free)
        XCTAssertEqual(KMood(.noClassesToday(next: nil)), .free)
    }

    func testEveryLoopStartsFromRest() {
        for mood in KMood.allCases { XCTAssertEqual(KMotion.at(0, mood), KMotion(), "\(mood)") }
    }

    func testEachMoodLoopsItsOwnWay() {
        XCTAssertEqual(KMotion.at(2, .free).scale, 0.93, accuracy: 0.0001)
        XCTAssertEqual(KMotion.at(1.5, .inClass).scale, 0.95, accuracy: 0.0001)
        XCTAssertEqual(KMotion.at(6.25, .event).degrees, 90, accuracy: 0.0001)
        XCTAssertEqual(KMotion.at(3, .still), KMotion())
        XCTAssertEqual(KMotion.at(3, .leaving), KMotion())
    }

    func testWhenNothingIsReadThePiecesStandAsTheK() {
        for piece in 0..<3 {
            XCTAssertEqual(KPose.of(.still, piece: piece), KPose())
            XCTAssertEqual(KPose.of(.free, piece: piece), KPose())
        }
        XCTAssertNotEqual(KPose.of(.inClass, piece: 1), KPose())
    }

    func testTwoFootprintsSlideDownAndTakeTurns() {
        let start = KSteps.prints(at: 0), soon = KSteps.prints(at: 0.1)
        XCTAssertEqual(start.count, 2)
        XCTAssertNotEqual(start[0].x, start[1].x, "one of each foot")
        for foot in 0..<2 { XCTAssertGreaterThan(soon[foot].y, start[foot].y, "the ground slides down") }
        // Half a walk later each foot is where the other one was.
        let later = KSteps.prints(at: KSteps.period / 2)
        XCTAssertEqual(later[0].y, start[1].y, accuracy: 0.0001)
        XCTAssertEqual(later[1].y, start[0].y, accuracy: 0.0001)
        for step in 0..<32 {
            let prints = KSteps.prints(at: Double(step) * KSteps.period / 32)
            XCTAssertGreaterThanOrEqual(prints.map(\.opacity).max() ?? 0, 0.99, "one is always whole")
        }
    }

    func testStandingStillBothFootprintsShow() {
        XCTAssertEqual(KSteps.prints(at: nil).map(\.opacity), [1, 1])
    }
}
