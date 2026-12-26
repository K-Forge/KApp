import XCTest
@testable import KApp

/// What a build is told about the server at compile time, and the three ways it can be wrong.
final class BuildConfigurationTests: XCTestCase {

    private let tenant = "11111111-2222-3333-4444-555555555555"
    private let client = "66666666-7777-8888-9999-000000000000"

    private func info(url: String = "https://kapp.example.org", tenant: String? = nil, client: String? = nil) -> [String: Any] {
        [
            BuildConfiguration.apiBaseURLKey: url,
            BuildConfiguration.tenantIDKey: tenant ?? self.tenant,
            BuildConfiguration.clientIDKey: client ?? self.client
        ]
    }

    private func defaults(_ values: [String: String]) -> UserDefaults {
        let suite = "BuildConfigurationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        values.forEach { defaults.set($1, forKey: $0) }
        return defaults
    }

    private func problem(_ info: [String: Any]?, cleartext: Bool = false) -> BuildConfiguration.Problem? {
        do { _ = try BuildConfiguration.read(from: info, allowsCleartext: cleartext); return nil }
        catch { return error as? BuildConfiguration.Problem }
    }

    // MARK: - Nothing configured

    func testWithNothingSetTheBuildIsNotConfigured() throws {
        XCTAssertNil(try BuildConfiguration.read(from: nil, allowsCleartext: false))
        XCTAssertNil(try BuildConfiguration.read(from: [:], allowsCleartext: false))
        // The Info.plist of a build with no local file has the keys, empty.
        XCTAssertNil(try BuildConfiguration.read(from: info(url: "", tenant: "", client: " "), allowsCleartext: false))
    }

    func testWithNothingSetTheLaunchArgumentsStillDecide() throws {
        XCTAssertEqual(try APIEnvironment.resolve(info: [:], defaults: defaults([:]), debug: false), .mock)
        XCTAssertEqual(try APIEnvironment.resolve(info: [:], defaults: defaults(["KAppAPI": "local"]), debug: false), .local)
    }

    // MARK: - Configured

    func testAllThreeGiveTheServerTenantAndClient() throws {
        let configuration = try XCTUnwrap(try BuildConfiguration.read(from: info(), allowsCleartext: false))
        XCTAssertEqual(configuration.apiBaseURL.absoluteString, "https://kapp.example.org")
        XCTAssertEqual(configuration.tenantID, tenant)
        XCTAssertEqual(configuration.clientID, client)
    }

    func testAConfiguredBuildTalksToTheRealServerNotTheMocks() throws {
        let environment = try APIEnvironment.resolve(info: info(), defaults: defaults([:]), debug: false)
        XCTAssertEqual(environment.baseURL.absoluteString, "https://kapp.example.org")
        XCTAssertFalse(environment.isMock)
        XCTAssertFalse(environment.isDemo)
    }

    func testAPortAndASingleTrailingSlashAreAllowed() throws {
        XCTAssertNotNil(try BuildConfiguration.read(from: info(url: "https://kapp.example.org:8443/"), allowsCleartext: false))
    }

    // MARK: - Launch arguments

    func testInADebugBuildLaunchArgumentsWinOverTheConfiguredServer() throws {
        let local = try APIEnvironment.resolve(info: info(), defaults: defaults(["KAppAPI": "local"]), debug: true)
        XCTAssertEqual(local, .local)
        let elsewhere = try APIEnvironment.resolve(
            info: info(), defaults: defaults(["KAppBaseURL": "http://192.168.1.20:4000"]), debug: true
        )
        XCTAssertEqual(elsewhere.baseURL.absoluteString, "http://192.168.1.20:4000")
    }

    func testAReleaseBuildIgnoresLaunchArguments() throws {
        let environment = try APIEnvironment.resolve(
            info: info(), defaults: defaults(["KAppAPI": "local", "KAppBaseURL": "http://evil.example:80"]), debug: false
        )
        XCTAssertEqual(environment.baseURL.absoluteString, "https://kapp.example.org")
    }

    // MARK: - Wrong

    func testAHalfConfigurationSaysWhichSettingsAreMissing() {
        XCTAssertEqual(problem(info(client: "")), .incomplete(missing: ["KAPP_CLIENT_ID"]))
        XCTAssertEqual(problem(info(url: "", tenant: "")), .incomplete(missing: ["KAPP_API_BASE_URL", "KAPP_TENANT_ID"]))
        XCTAssertEqual(problem([BuildConfiguration.tenantIDKey: tenant]),
                       .incomplete(missing: ["KAPP_API_BASE_URL", "KAPP_CLIENT_ID"]))
    }

    func testAHalfConfigurationStopsTheLaunchInsteadOfFallingBackToTheMocks() {
        XCTAssertThrowsError(try APIEnvironment.resolve(info: info(tenant: " "), defaults: defaults([:]), debug: true)) {
            XCTAssertEqual($0 as? BuildConfiguration.Problem, .incomplete(missing: ["KAPP_TENANT_ID"]))
        }
        // Not even a launch argument rescues it: the file is wrong and that is what must be fixed.
        XCTAssertThrowsError(try APIEnvironment.resolve(info: info(tenant: ""), defaults: defaults(["KAppAPI": "local"]), debug: true))
    }

    func testAnAddressThatIsNotOneIsRefused() {
        for bad in ["kapp.example.org", "https://", "https://kapp example.org", "https://kapp.example.org/api",
                    "https://kapp.example.org?x=1", "https://kapp.example.org#top", "https://user@kapp.example.org",
                    "ftp://kapp.example.org", "https:/kapp.example.org"] {
            XCTAssertEqual(problem(info(url: bad), cleartext: true), .notAnAddress, bad)
        }
    }

    func testPlainHTTPIsOnlyForADebugBuild() throws {
        XCTAssertEqual(problem(info(url: "http://192.168.1.20:8080"), cleartext: false), .notSecure)
        XCTAssertNil(problem(info(url: "http://192.168.1.20:8080"), cleartext: true))
    }

    func testAnIdentifierThatIsNotAUUIDIsRefused() {
        XCTAssertEqual(problem(info(tenant: "organizations")), .notAnIdentifier(key: BuildConfiguration.tenantIDKey))
        XCTAssertEqual(problem(info(client: "1234")), .notAnIdentifier(key: BuildConfiguration.clientIDKey))
    }

    func testTheMessagesNameTheSettingAndNeverItsValue() {
        let secret = "11111111-2222-3333-4444-5555555555ZZ"
        let wrong = problem(info(tenant: secret))
        XCTAssertEqual(wrong, .notAnIdentifier(key: BuildConfiguration.tenantIDKey))
        XCTAssertTrue(wrong?.message.contains("KAPP_TENANT_ID") == true)
        XCTAssertFalse(wrong?.message.contains(secret) == true)
        XCTAssertFalse(problem(info(url: "https://kapp.example.org/api"))?.message.contains("kapp.example.org") == true)
    }
}
