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
    }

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
            services: Services(auth: auth, profile: profile),
            microsoft: MockMicrosoftSignIn(),
            client: nil,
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
        await login.signIn()
        XCTAssertEqual(login.error, .rejected)
        XCTAssertNil(app.workspace)
    }

    func testADeactivatedAccountIsToldSo() async {
        let app = app(profile: StubProfile(), auth: StubAuth(answer: .failure(.forbidden)))
        let login = LoginViewModel(app: app)
        await login.signIn()
        XCTAssertEqual(login.error, .deactivated)
    }

    func testSigningOutReturnsToTheLogin() async {
        let app = app(profile: StubProfile(.success(Self.profile(["ROLE_STAFF"]))))
        await app.start(Self.token(["ROLE_STAFF"]))
        app.signOut()
        XCTAssertNil(app.workspace)
    }
}
