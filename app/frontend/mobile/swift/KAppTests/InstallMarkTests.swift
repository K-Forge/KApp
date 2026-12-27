import XCTest
@testable import KApp

final class InstallMarkTests: XCTestCase {
    private var folder: URL!
    private var wipes = 0

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("install-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private var mark: InstallMark { InstallMark(file: folder.appendingPathComponent("installed")) }

    private func launch(wipeGoesWell: Bool = true) {
        mark.check {
            wipes += 1
            return wipeGoesWell
        }
    }

    func testTheFirstLaunchWipesAndTheNextOnesCloseNothing() {
        launch()
        launch()
        XCTAssertEqual(wipes, 1)
    }

    func testAWipeThatFailsLeavesNoMarkAndIsTriedAgain() {
        launch(wipeGoesWell: false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: mark.file.path))

        launch()
        launch()
        XCTAssertEqual(wipes, 2)
    }

    /// `UserDefaults` empty, as a process started before the first unlock reads it, changes nothing: the file decides.
    func testAMarkThatIsThereIsEnough() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: mark.file)

        launch()

        XCTAssertEqual(wipes, 0)
    }

    func testTheMarkStaysOutOfTheBackups() throws {
        launch()
        XCTAssertEqual(try mark.file.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }
}
