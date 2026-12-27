import XCTest

/// The demo never turns either: the same rules as the app (Brian, 2026-12-26): iPhone only, upright only. System sheets that open over the app, such as
/// Microsoft's sign-in, the camera and the photos, take their orientations from the app, so they cannot leave it turned.
final class PortraitOnlyTests: XCTestCase {

    func testTheAppDeclaresPortraitAndNothingElse() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertEqual(info["UISupportedInterfaceOrientations"] as? [String], ["UIInterfaceOrientationPortrait"])
        // An iPad key would let the app turn on an iPad.
        XCTAssertNil(info["UISupportedInterfaceOrientations~ipad"])
    }

    func testTheAppIsForTheIPhoneOnly() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertEqual(info["UIDeviceFamily"] as? [Int], [1])
    }

    func testNoScreenAsksForAnotherOrientation() throws {
        // A view controller that overrode supportedInterfaceOrientations could turn the app back from a presented screen.
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let files = ["KApp", "KAppDemo"].flatMap { folder in
            FileManager.default.enumerator(at: source.appendingPathComponent(folder), includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(text.contains("supportedInterfaceOrientations"), file.lastPathComponent)
            XCTAssertFalse(text.contains("requestGeometryUpdate"), file.lastPathComponent)
        }
    }
}
