import XCTest

/// The demo build (#424) is a separate target, so nothing of it may reach the app people install.
/// The tests run inside the normal app, which is what makes this a check of the real binary.
final class NormalBuildHasNoDemoTests: XCTestCase {

    func testTheNormalAppCarriesNoDemoCode() {
        XCTAssertNil(NSClassFromString("KApp.DemoURLProtocol"))
        XCTAssertNil(NSClassFromString("KApp.DemoBackend"))
    }

    func testTheNormalAppCarriesNoDemoData() {
        XCTAssertNil(Bundle.main.url(forResource: "demo", withExtension: nil))
        XCTAssertNil(Bundle.main.url(forResource: "microsoft", withExtension: "json", subdirectory: "demo/post/auth"))
    }
}
