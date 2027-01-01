import UIKit
import XCTest
@testable import KApp

@MainActor
final class AppearanceTests: XCTestCase {

    func testTheSystemChoiceFollowsThePhone() {
        XCTAssertEqual(Appearance.system.style, .unspecified)
    }

    func testEachOtherChoiceForcesItsStyle() {
        XCTAssertEqual(Appearance.light.style, .light)
        XCTAssertEqual(Appearance.dark.style, .dark)
    }

    func testGoingBackToTheSystemLetsGoOfTheWindow() {
        let window = UIWindow()
        Appearance.dark.apply(to: [window])
        XCTAssertEqual(window.overrideUserInterfaceStyle, .dark)
        Appearance.system.apply(to: [window])
        XCTAssertEqual(window.overrideUserInterfaceStyle, .unspecified)
    }

    func testAnUnknownSavedValueIsNoChoice() {
        XCTAssertNil(Appearance(rawValue: "sepia"))
    }
}
