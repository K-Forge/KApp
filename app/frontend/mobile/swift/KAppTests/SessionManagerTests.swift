import XCTest
@testable import KApp

/// The renewal rules of `/auth/refresh`: one at a time, two minutes early, and a refused refresh
/// token ends the session instead of being tried again.
@MainActor
final class SessionManagerTests: XCTestCase {

    private final class Clock {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
    }

    private final class CountingAuth: AuthService {
        var refreshAnswer: Result<TokenResponse, APIError> = .success(token("access-2", refresh: "refresh-2"))
        private(set) var refreshed: [String] = []
        private(set) var loggedOut: [String] = []
        /// Lets a test hold the renewal open while others ask for a token.
        var gate: CheckedContinuation<Void, Never>?
        var holdRefresh = false

        func signInWithMicrosoft(idToken: String) async throws -> TokenResponse {
            Self.token("access-1", refresh: "refresh-1")
        }

        func refresh(refreshToken: String) async throws -> TokenResponse {
            refreshed.append(refreshToken)
            if holdRefresh { await withCheckedContinuation { gate = $0 } }
            return try refreshAnswer.get()
        }

        func logout(refreshToken: String) async throws {
            loggedOut.append(refreshToken)
        }

        nonisolated static func token(_ access: String, refresh: String?) -> TokenResponse {
            TokenResponse(
                accessToken: access, tokenType: "Bearer", expiresIn: 900,
                refreshToken: refresh, refreshExpiresIn: refresh == nil ? nil : 2_592_000,
                userId: "3f8a1c2e", roles: refresh == nil ? ["ROLE_GUEST"] : ["ROLE_STUDENT"]
            )
        }
    }

    private let clock = Clock()
    private let auth = CountingAuth()
    private let store = MemorySessionStore()
    private var ended: [Bool] = []

    private func manager() -> SessionManager {
        let manager = SessionManager(auth: auth, store: store, now: { [clock] in clock.now })
        manager.onEnded = { [weak self] in self?.ended.append($0) }
        return manager
    }

    func testAFreshTokenIsHandedOutWithoutRenewing() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        let token = await sessions.accessToken()
        XCTAssertEqual(token, "access-1")
        XCTAssertEqual(auth.refreshed, [])
        XCTAssertEqual(store.session?.accessToken, "access-1")
    }

    func testATokenTwoMinutesFromExpiryIsRenewedAndBothTokensRotate() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        clock.now += 900 - SessionManager.renewMargin
        let token = await sessions.accessToken()
        XCTAssertEqual(token, "access-2")
        XCTAssertEqual(auth.refreshed, ["refresh-1"])
        XCTAssertEqual(store.session?.refreshToken, "refresh-2")
    }

    func testRequestsWaitingOnOneRenewalShareIt() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        clock.now += 900
        auth.holdRefresh = true
        async let first = sessions.accessToken()
        async let second = sessions.accessToken()
        while auth.gate == nil { await Task.yield() }
        auth.gate?.resume()
        let tokens = await [first, second]
        XCTAssertEqual(tokens, ["access-2", "access-2"])
        XCTAssertEqual(auth.refreshed, ["refresh-1"])
    }

    func testARequestRefusedWithAReplacedTokenTakesTheNewOne() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        clock.now += 900
        _ = await sessions.accessToken()
        let retried = await sessions.renewAfterRejection("access-1")
        XCTAssertEqual(retried, "access-2")
        XCTAssertEqual(auth.refreshed, ["refresh-1"])
    }

    func testARefusedRefreshTokenEndsTheSessionAsExpired() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        auth.refreshAnswer = .failure(.unauthorized)
        let retried = await sessions.renewAfterRejection("access-1")
        XCTAssertNil(retried)
        XCTAssertNil(sessions.session)
        XCTAssertNil(store.session)
        XCTAssertEqual(ended, [true])
    }

    func testAnUnreachableServerKeepsTheSession() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        clock.now += 900 - 60
        auth.refreshAnswer = .failure(.offline)
        let token = await sessions.accessToken()
        XCTAssertEqual(token, "access-1")
        XCTAssertNotNil(sessions.session)
        XCTAssertEqual(ended, [])
    }

    func testAVisitorsPassIsNeverRenewed() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("guest", refresh: nil))
        clock.now += 900 - 60
        let late = await sessions.accessToken()
        XCTAssertEqual(late, "guest")
        clock.now += 60
        let over = await sessions.accessToken()
        XCTAssertNil(over)
        XCTAssertEqual(auth.refreshed, [])
        XCTAssertEqual(ended, [true])
    }

    func testSigningOutRevokesTheRefreshTokenAndForgetsBoth() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        await sessions.signOut()
        XCTAssertEqual(auth.loggedOut, ["refresh-1"])
        XCTAssertNil(store.session)
        XCTAssertEqual(ended, [false])
    }

    func testSigningOutDuringARenewalLeavesTheStoreEmpty() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        clock.now += 900
        auth.holdRefresh = true
        async let renewed = sessions.accessToken()
        while auth.gate == nil { await Task.yield() }
        await sessions.signOut()
        auth.gate?.resume()
        let token = await renewed
        XCTAssertNil(token)
        XCTAssertNil(sessions.session)
        XCTAssertNil(store.session)
        XCTAssertEqual(ended, [false])
    }

    func testARefusalDuringARenewalDoesNotEndAnotherAccountsSession() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        clock.now += 900
        auth.holdRefresh = true
        auth.refreshAnswer = .failure(.unauthorized)
        async let renewed = sessions.accessToken()
        while auth.gate == nil { await Task.yield() }
        await sessions.signOut()
        sessions.start(CountingAuth.token("other-access", refresh: "other-refresh"))
        auth.gate?.resume()
        _ = await renewed
        XCTAssertEqual(sessions.session?.refreshToken, "other-refresh")
        XCTAssertEqual(store.session?.refreshToken, "other-refresh")
        XCTAssertEqual(ended, [false])
    }

    func testAnotherAccountSigningInDuringARenewalIsNotOverwritten() async {
        let sessions = manager()
        sessions.start(CountingAuth.token("access-1", refresh: "refresh-1"))
        clock.now += 900
        auth.holdRefresh = true
        async let renewed = sessions.accessToken()
        while auth.gate == nil { await Task.yield() }
        sessions.start(CountingAuth.token("other-access", refresh: "other-refresh"))
        auth.gate?.resume()
        _ = await renewed
        XCTAssertEqual(sessions.session?.accessToken, "other-access")
        XCTAssertEqual(store.session?.refreshToken, "other-refresh")
        XCTAssertEqual(ended, [])
    }

    func testAnExpiredSavedSessionIsDroppedAtLaunch() {
        let old = Session(CountingAuth.token("access-1", refresh: "refresh-1"), issuedAt: clock.now - 3_000_000)
        store.save(old)
        let sessions = manager()
        XCTAssertNil(sessions.session)
        XCTAssertNil(store.session)
    }
}
