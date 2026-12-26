import XCTest
@testable import KApp

/// From the token to the tabs: the profile's roles win, and a visitor is never asked for one.
@MainActor
final class AppModelTests: XCTestCase {

    private final class StubProfile: ProfileService {
        var answers: [Result<UserProfile, APIError>]
        private(set) var calls = 0

        init(_ answers: Result<UserProfile, APIError>...) {
            self.answers = answers
        }

        func myProfile() async throws -> UserProfile {
            calls += 1
            return try answers.removeFirst().get()
        }
    }

    private struct StubAuth: AuthService {
        var answer: Result<TokenResponse, APIError> = .success(token(["ROLE_STUDENT"]))

        func signInWithMicrosoft(idToken: String) async throws -> TokenResponse {
            try answer.get()
        }

        func refresh(refreshToken: String) async throws -> TokenResponse {
            throw APIError.unauthorized
        }

        func logout(refreshToken: String) async throws {}
    }

    /// Returns at once: the mock sign-in never opens a page.
    private static let noPage: WebAuthenticate = { url, _ in url }

    nonisolated private static func token(_ roles: [String]) -> TokenResponse {
        TokenResponse(
            accessToken: "access", tokenType: "Bearer", expiresIn: 3600,
            refreshToken: roles == ["ROLE_GUEST"] ? nil : "refresh",
            refreshExpiresIn: roles == ["ROLE_GUEST"] ? nil : 2_592_000,
            userId: "3f8a1c2e", roles: roles
        )
    }

    private static func profile(_ roles: [String]) -> UserProfile {
        UserProfile(
            id: "3f8a1c2e", email: "laura.gomez@konradlorenz.edu.co",
            firstName: "Laura Marcela", lastName: "Gómez Restrepo", avatarUrl: nil,
            roles: roles, active: true, academic: nil
        )
    }

    private func app(profile: StubProfile, auth: StubAuth = StubAuth()) -> AppModel {
        let suite = "AppModelTests.\(UUID().uuidString)"
        return AppModel(
            environment: .mock,
            services: Services(auth: auth, profile: profile, schedule: StubSchedule(), map: StubMap(), semaphore: StubSemaphore()),
            microsoft: MockMicrosoftSignIn(),
            sessions: SessionManager(auth: auth, store: MemorySessionStore()),
            defaults: UserDefaults(suiteName: suite)!
        )
    }

    func testTheProfilesRolesDecideTheTabsOverTheTokens() async {
        // Against the mocks the token is always a student's; the profile example is a professor.
        let app = app(profile: StubProfile(.success(Self.profile(["ROLE_PROFESSOR"]))))
        await app.start(Self.token(["ROLE_STUDENT"]))
        XCTAssertEqual(app.workspace?.destinations, [.profile, .home, .map, .schedule])
        XCTAssertEqual(app.workspace?.selectedTab, .home)
    }

    func testWhenTheProfileFailsTheTokensRolesStandIn() async {
        let app = app(profile: StubProfile(.failure(.offline)))
        await app.start(Self.token(["ROLE_STUDENT"]))
        XCTAssertEqual(app.workspace?.destinations, KAppDestination.allCases)
        XCTAssertEqual(app.workspace?.profile, .failed(.offline))
    }

    func testAVisitorOpensOnTheMapWithoutAskingForAProfile() async {
        let profile = StubProfile()
        let app = app(profile: profile)
        await app.start(Self.token(["ROLE_GUEST"]))
        XCTAssertEqual(app.workspace?.destinations, [.map])
        XCTAssertEqual(app.workspace?.selectedTab, .map)
        XCTAssertEqual(profile.calls, 0)
    }

    func testAnAccountWithNoRoleCannotOpenAcademicTabs() async {
        let app = app(profile: StubProfile(.success(Self.profile(["ROLE_UNASSIGNED"]))))
        await app.start(Self.token(["ROLE_UNASSIGNED"]))
        app.workspace?.open(.semaphore)
        XCTAssertEqual(app.workspace?.selectedTab, .home)
        XCTAssertEqual(app.workspace?.destinations, [.profile, .home, .map])
    }

    func testARoleGivenSinceTheSignInShowsUpOnTheNextReload() async {
        let app = app(profile: StubProfile(
            .success(Self.profile(["ROLE_UNASSIGNED"])),
            .success(Self.profile(["ROLE_STUDENT"]))
        ))
        await app.start(Self.token(["ROLE_UNASSIGNED"]))
        await app.workspace?.reloadProfile()
        XCTAssertEqual(app.workspace?.destinations, KAppDestination.allCases)
    }

    func testLosingTheRoleWhileOnItsTabFallsBackToAVisibleOne() async {
        let app = app(profile: StubProfile(
            .success(Self.profile(["ROLE_STUDENT"])),
            .success(Self.profile(["ROLE_UNASSIGNED"]))
        ))
        await app.start(Self.token(["ROLE_STUDENT"]))
        app.workspace?.open(.semaphore)
        await app.workspace?.reloadProfile()
        XCTAssertEqual(app.workspace?.selectedTab, .profile)
    }

    func testARefusedIdTokenSaysSoAndStaysOnTheLogin() async {
        let app = app(profile: StubProfile(), auth: StubAuth(answer: .failure(.unauthorized)))
        let login = LoginViewModel(app: app)
        await login.signIn(authenticate: Self.noPage)
        XCTAssertEqual(login.error, .rejected)
        XCTAssertNil(app.workspace)
    }

    func testADeactivatedAccountIsToldSo() async {
        let app = app(profile: StubProfile(), auth: StubAuth(answer: .failure(.forbidden)))
        let login = LoginViewModel(app: app)
        await login.signIn(authenticate: Self.noPage)
        XCTAssertEqual(login.error, .deactivated)
    }

    func testSigningOutReturnsToTheLogin() async {
        let app = app(profile: StubProfile(.success(Self.profile(["ROLE_STAFF"]))))
        await app.start(Self.token(["ROLE_STAFF"]))
        await app.signOut()
        XCTAssertNil(app.workspace)
        XCTAssertNil(app.sessions.session)
        XCTAssertNil(app.signedOutNotice)
    }

    func testASavedSessionOpensItsTabsAndReadsTheProfileAgain() async {
        let auth = StubAuth()
        let saved = Session(Self.token(["ROLE_STUDENT"]), issuedAt: Date(), profileRoles: ["ROLE_PROFESSOR"])
        let app = AppModel(
            environment: .mock,
            services: Services(
                auth: auth, profile: StubProfile(.success(Self.profile(["ROLE_PROFESSOR"]))),
                schedule: StubSchedule(), map: StubMap(), semaphore: StubSemaphore()
            ),
            microsoft: MockMicrosoftSignIn(),
            sessions: SessionManager(auth: auth, store: MemorySessionStore(session: saved)),
            defaults: UserDefaults(suiteName: "AppModelTests.\(UUID().uuidString)")!
        )
        XCTAssertEqual(app.workspace?.profile, .loading)
        XCTAssertEqual(app.workspace?.destinations, [.profile, .home, .map, .schedule])
        await app.workspace?.reloadProfile()
        XCTAssertEqual(app.workspace?.profile, .loaded(Self.profile(["ROLE_PROFESSOR"])))
    }

    func testASavedSessionReadsItsProfileAtLaunchOnceEvenIfPerfilOpensMeanwhile() async {
        let auth = StubAuth()
        let profile = StubProfile(.success(Self.profile(["ROLE_PROFESSOR"])))
        let saved = Session(Self.token(["ROLE_STUDENT"]), issuedAt: Date(), profileRoles: ["ROLE_STUDENT"])
        let app = AppModel(
            environment: .mock,
            services: Services(auth: auth, profile: profile, schedule: StubSchedule(), map: StubMap(), semaphore: StubSemaphore()),
            microsoft: MockMicrosoftSignIn(),
            sessions: SessionManager(auth: auth, store: MemorySessionStore(session: saved)),
            defaults: UserDefaults(suiteName: "AppModelTests.\(UUID().uuidString)")!
        )
        // Perfil's own `.task` asks while the launch read may still be open.
        await app.workspace?.reloadProfile()
        for _ in 0..<5 { await Task.yield() }
        XCTAssertEqual(profile.calls, 1)
        XCTAssertEqual(app.workspace?.profile, .loaded(Self.profile(["ROLE_PROFESSOR"])))
        XCTAssertEqual(app.workspace?.destinations, [.profile, .home, .map, .schedule])
    }

    func testClosingMicrosoftsPageIsNotAnError() async {
        struct Cancelling: MicrosoftSignIn {
            var isFake: Bool { false }
            func idToken(authenticate: WebAuthenticate) async throws -> String {
                throw MicrosoftSignInError.cancelled
            }
        }
        let auth = StubAuth()
        let app = AppModel(
            environment: .mock,
            services: Services(auth: auth, profile: StubProfile(), schedule: StubSchedule(), map: StubMap(), semaphore: StubSemaphore()),
            microsoft: Cancelling(),
            sessions: SessionManager(auth: auth, store: MemorySessionStore()),
            defaults: UserDefaults(suiteName: "AppModelTests.\(UUID().uuidString)")!
        )
        let login = LoginViewModel(app: app)
        await login.signIn(authenticate: Self.noPage)
        XCTAssertNil(login.error)
        XCTAssertNil(app.workspace)
    }

    // MARK: Profile photo (#459)

    private func appWithPhoto(profile: StubProfile, folder: URL) -> AppModel {
        let auth = StubAuth()
        return AppModel(
            environment: .mock,
            services: Services(auth: auth, profile: profile, schedule: StubSchedule(), map: StubMap(), semaphore: StubSemaphore(),
                               avatar: LocalAvatar(folder: folder)),
            microsoft: MockMicrosoftSignIn(),
            sessions: SessionManager(auth: auth, store: MemorySessionStore()),
            defaults: UserDefaults(suiteName: "AppModelTests.\(UUID().uuidString)")!
        )
    }

    func testTheSignedInAccountGetsItsPhotoAndAVisitorGetsNoOption() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ws-photo-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = appWithPhoto(profile: StubProfile(.success(Self.profile(["ROLE_STUDENT"]))), folder: folder)
        await app.start(Self.token(["ROLE_STUDENT"]))
        let model = try XCTUnwrap(app.workspace?.photo)
        XCTAssertEqual(model.account, "3f8a1c2e", "the account is the profile's, read once it is loaded")

        let visitors = appWithPhoto(profile: StubProfile(.failure(.offline)), folder: folder)
        await visitors.start(Self.token(["ROLE_GUEST"]))
        XCTAssertNil(visitors.workspace?.photo, "a visitor has no profile and no photo to keep")
    }

    func testABuildWithoutAStoreHasNoPhotoOption() async {
        let app = app(profile: StubProfile(.success(Self.profile(["ROLE_STUDENT"]))))
        await app.start(Self.token(["ROLE_STUDENT"]))
        XCTAssertNil(app.workspace?.photo)
    }

    func testASignedInMemberCannotLeaveAsAVisitor() async {
        let app = app(profile: StubProfile(.success(Self.profile(["ROLE_STUDENT"]))))
        await app.start(Self.token(["ROLE_STUDENT"]))
        app.leaveAsVisitor()
        XCTAssertNotNil(app.workspace, "a member's way out is Cerrar sesión, which revokes the session")
    }
}
