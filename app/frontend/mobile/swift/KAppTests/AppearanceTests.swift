import SwiftUI
import XCTest
@testable import KApp

@MainActor
final class AppearanceTests: XCTestCase {

    func testTheSystemChoiceFollowsThePhone() {
        XCTAssertNil(Appearance.system.scheme)
    }

    func testEachOtherChoiceForcesItsScheme() {
        XCTAssertEqual(Appearance.light.scheme, .light)
        XCTAssertEqual(Appearance.dark.scheme, .dark)
    }

    func testAnUnknownSavedValueIsNoChoice() {
        XCTAssertNil(Appearance(rawValue: "sepia"))
    }
}
