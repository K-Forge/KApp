import XCTest
@testable import KApp

/// The normal app lives in the device's time; only the demo build (#424) moves it.
final class AppClockTests: XCTestCase {

    func testTheNormalAppUsesTheDevicesClock() {
        XCTAssertEqual(AppClock.offset, 0)
        XCTAssertLessThan(abs(AppClock.now().timeIntervalSinceNow), 1)
        let real = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(AppClock.at(real), real)
    }
}
