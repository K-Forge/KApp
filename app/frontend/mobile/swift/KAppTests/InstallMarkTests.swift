import XCTest
@testable import KApp

final class InstallMarkTests: XCTestCase {
    private let suite = "install-\(UUID().uuidString)"
    private var defaults: UserDefaults!
    private var wipes = 0

    override func setUp() { defaults = UserDefaults(suiteName: suite) }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func launch(unlocked: Bool = true) {
        InstallMark(defaults: defaults, protectedDataAvailable: { unlocked }).check { wipes += 1 }
    }

    func testTheFirstLaunchWipesAndTheNextOnesCloseNothing() {
        launch()
        launch()
        XCTAssertEqual(wipes, 1)
    }

    func testBeforeTheFirstUnlockNothingIsWipedNorMarkedAndItIsAskedAgain() {
        launch(unlocked: false)
        XCTAssertEqual(wipes, 0)
        XCTAssertNil(defaults.object(forKey: InstallMark.key))

        launch()
        XCTAssertEqual(wipes, 1)
    }

    func testAMarkedInstallIsLeftAloneWhateverTheLock() {
        launch()
        launch(unlocked: false)
        launch()
        XCTAssertEqual(wipes, 1)
    }
}
