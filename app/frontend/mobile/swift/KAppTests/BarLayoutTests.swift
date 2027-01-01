import XCTest
@testable import KApp

final class BarLayoutTests: XCTestCase {

    private let student = KAppDestination.visible(to: .student)

    func testWithNothingSavedItIsTheRolesDefault() {
        XCTAssertEqual(BarLayout(offered: student, saved: nil).tabs, student)
    }

    func testASavedOrderIsKeptAndUnknownAndRepeatedNamesAreSkipped() {
        let layout = BarLayout(offered: student, saved: ["map", "points", "home", "map", "schedule"])
        XCTAssertEqual(layout.tabs, [.map, .home, .schedule])
        XCTAssertEqual(layout.removed, [.profile, .semaphore])
    }

    func testARoleChangeDropsWhatItCannotOpenAndKeepsTheRest() {
        let layout = BarLayout(offered: KAppDestination.visible(to: .staff), saved: ["semaphore", "schedule", "map", "home"])
        XCTAssertEqual(layout.tabs, [.map, .home, .profile], "three, in the order kept, completed from the default")
    }

    func testInicioCannotBeTakenOutNorTheBarGoUnderThree() {
        var layout = BarLayout(offered: student, saved: nil)
        layout.remove(.home)
        XCTAssertTrue(layout.tabs.contains(.home))
        layout.remove(.profile)
        layout.remove(.semaphore)
        XCTAssertEqual(layout.tabs.count, 3)
        layout.remove(.map)
        XCTAssertEqual(layout.tabs, [.home, .map, .schedule])
    }

    func testMovingClampsToTheBarAndResetGoesBack() {
        var layout = BarLayout(offered: student, saved: nil)
        layout.move(.schedule, to: -3)
        XCTAssertEqual(layout.tabs.first, .schedule)
        layout.move(.schedule, to: 40)
        XCTAssertEqual(layout.tabs, student)
        layout.move(.map, to: 0)
        XCTAssertFalse(layout.isDefault)
        layout.reset()
        XCTAssertTrue(layout.isDefault)
    }

    func testAddingPutsItAtTheEndOnce() {
        var layout = BarLayout(offered: student, saved: ["home", "map", "schedule"])
        layout.add(.profile)
        layout.add(.profile)
        XCTAssertEqual(layout.tabs, [.home, .map, .schedule, .profile])
    }
}
