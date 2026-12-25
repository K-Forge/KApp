import XCTest
@testable import KAppDemo

/// The counterpart of `NormalBuildHasNoDemoTests`: the demo app does carry what the normal one must not, so
/// that check is looking for the right names.
final class DemoTargetTests: XCTestCase {

    func testTheDemoAppCarriesItsCodeAndItsData() {
        XCTAssertNotNil(NSClassFromString("KAppDemo.DemoURLProtocol"))
        XCTAssertNotNil(Bundle.main.url(forResource: "demo", withExtension: nil))
        XCTAssertNotNil(BundleDemoFiles().read("post/auth/microsoft.json"))
    }

    func testTheDemoNeverReachesANetwork() {
        XCTAssertEqual(APIEnvironment.demo.baseURL.host, "demo.invalid")
    }
}
