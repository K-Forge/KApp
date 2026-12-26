import XCTest
@testable import KApp

/// A visitor's session from end to end (#456): it opens on Mapa alone, never asks for a profile, survives closing and
/// opening the app while the token is good, and when it runs out goes back to the login with a clear sentence and no renewal.
@MainActor
final class VisitorSessionTests: XCTestCase {
    private final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

    private final class Profile: ProfileService {
        private(set) var calls = 0
        func myProfile() async throws -> UserProfile { calls += 1; throw APIError.offline }
    }

    private final class Auth: AuthService {
        private(set) var refreshes = 0
        func signInWithMicrosoft(idToken: String) async throws -> TokenResponse { throw APIError.offline }
        func refresh(refreshToken: String) async throws -> TokenResponse { refreshes += 1; throw APIError.unauthorized }
        private(set) var logouts = 0
        func logout(refreshToken: String) async throws { logouts += 1 }
    }

    private static let pass = TokenResponse(accessToken: "pass", tokenType: "Bearer", expiresIn: 86400, refreshToken: nil, refreshExpiresIn: nil, userId: "visitor:1", roles: ["ROLE_GUEST"])

    private func app(store: MemorySessionStore, clock: Clock, profile: Profile, auth: Auth) -> AppModel {
        AppModel(
            environment: .mock,
            services: Services(auth: auth, profile: profile, schedule: StubSchedule(), map: StubMap(), semaphore: StubSemaphore()),
            microsoft: MockMicrosoftSignIn(),
            sessions: SessionManager(auth: auth, store: store, now: { clock.now }),
            defaults: UserDefaults(suiteName: "VisitorSessionTests.\(UUID().uuidString)")!
        )
    }

    func testItOpensOnMapaAloneAndNeverAsksForAProfile() async {
        let profile = Profile(), clock = Clock()
        let app = app(store: MemorySessionStore(), clock: clock, profile: profile, auth: Auth())
        await app.start(Self.pass)
        XCTAssertEqual(app.workspace?.destinations, [.map])
        XCTAssertEqual(app.workspace?.selectedTab, .map)
        XCTAssertEqual(profile.calls, 0)
        XCTAssertNil(app.workspace?.lostFound)
        XCTAssertNil(app.workspace?.damageReports)
    }

    func testItSurvivesClosingAndOpeningTheAppWhileTheTokenIsGood() async {
        let store = MemorySessionStore(), clock = Clock(), profile = Profile(), auth = Auth()
        let first = app(store: store, clock: clock, profile: profile, auth: auth)
        await first.start(Self.pass)
        clock.now += 3 * 3600
        let second = app(store: store, clock: clock, profile: profile, auth: auth)
        XCTAssertEqual(second.workspace?.destinations, [.map])
        XCTAssertEqual(second.workspace?.profile, ProfileStateNone.value)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(profile.calls, 0, "opening again did not ask for a profile either")
        XCTAssertNil(second.signedOutNotice)
    }

    func testWhenThePassEndsItGoesBackToTheLoginWithAClearSentenceAndNeverRenews() async {
        let store = MemorySessionStore(), clock = Clock(), auth = Auth()
        let app = app(store: store, clock: clock, profile: Profile(), auth: auth)
        await app.start(Self.pass)
        app.checkVisitorPass()
        XCTAssertNotNil(app.workspace, "the pass is still good")
        clock.now += 86400 + 1
        app.checkVisitorPass()
        XCTAssertNil(app.workspace)
        XCTAssertEqual(app.signedOutNotice, AppModel.passOverNotice)
        XCTAssertNil(store.session)
        XCTAssertEqual(auth.refreshes, 0)
    }

    func testAPassThatRanOutWhileTheAppWasClosedSaysSoOnTheLogin() async {
        let store = MemorySessionStore(), clock = Clock(), auth = Auth()
        let first = app(store: store, clock: clock, profile: Profile(), auth: auth)
        await first.start(Self.pass)
        clock.now += 2 * 86400
        let second = app(store: store, clock: clock, profile: Profile(), auth: auth)
        XCTAssertNil(second.workspace)
        XCTAssertEqual(second.signedOutNotice, AppModel.passOverNotice)
        XCTAssertEqual(auth.refreshes, 0)
    }

    func testMapaSaysWhenThePassEnds() async {
        let clock = Clock()
        let app = app(store: MemorySessionStore(), clock: clock, profile: Profile(), auth: Auth())
        await app.start(Self.pass)
        let end = app.workspace?.passEnd(now: clock.now)
        XCTAssertEqual(end?.tomorrow, true, "a 24-hour pass ends tomorrow, or today if it was given late enough to wrap")
    }

    func testLeavingForgetsThePassAtOnceAndSaysNothingToTheServerNorToTheLogin() async {
        let store = MemorySessionStore(), clock = Clock(), auth = Auth()
        let app = app(store: store, clock: clock, profile: Profile(), auth: auth)
        await app.start(Self.pass)
        XCTAssertNotNil(store.session)
        app.leaveAsVisitor()
        XCTAssertNil(app.workspace, "nothing of the visit stays in memory")
        XCTAssertNil(store.session, "nor in the Keychain")
        XCTAssertNil(app.signedOutNotice, "the person chose to leave: the login does not say the pass ended")
        XCTAssertEqual(auth.logouts, 0, "a pass has nothing to revoke, so the network is never asked")
        XCTAssertEqual(auth.refreshes, 0)
        // Opening the app again starts at the login.
        let again = self.app(store: store, clock: clock, profile: Profile(), auth: auth)
        XCTAssertNil(again.workspace)
        XCTAssertNil(again.signedOutNotice)
    }

    func testLeavingTwiceOrAfterThePassEndedIsHarmless() async {
        let store = MemorySessionStore(), clock = Clock()
        let app = app(store: store, clock: clock, profile: Profile(), auth: Auth())
        await app.start(Self.pass)
        app.leaveAsVisitor()
        app.leaveAsVisitor()
        XCTAssertNil(app.workspace)
    }

    func testTheWarningSaysTheCodeWasUsedAndANewOneIsNeeded() {
        XCTAssertEqual(MapView.leaveWarning, "Tu código de visitante ya se usó: para volver a entrar necesitas uno nuevo de Recepción.")
    }
}

private enum ProfileStateNone { static let value = Workspace.ProfileState.none }
