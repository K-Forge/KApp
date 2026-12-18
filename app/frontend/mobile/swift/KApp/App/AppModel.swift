import Foundation
import Observation

/// Whether somebody is signed in, and everything that only exists while they are.
@Observable
@MainActor
final class AppModel {

    /// Set while signed in. A new one per sign-in, so a second account never sees the first one's.
    private(set) var workspace: Workspace?

    /// Why the person is looking at the login when it was not their choice: "Tu sesión expiró".
    private(set) var signedOutNotice: String?

    /// The example of `GET /api/users/me` the mocks answer with. Kept across launches.
    var mockProfile: MockProfile {
        didSet { defaults.set(mockProfile.rawValue, forKey: Self.mockProfileKey) }
    }

    let environment: APIEnvironment
    let services: Services
    let microsoft: MicrosoftSignIn
    private let client: APIClient?
    private let defaults: UserDefaults

    private static let mockProfileKey = "KAppMockProfile"

    init(
        environment: APIEnvironment,
        services: Services,
        microsoft: MicrosoftSignIn,
        client: APIClient?,
        defaults: UserDefaults = .standard
    ) {
        self.environment = environment
        self.services = services
        self.microsoft = microsoft
        self.client = client
        self.defaults = defaults
        mockProfile = defaults.string(forKey: Self.mockProfileKey).flatMap(MockProfile.init(rawValue:)) ?? .student

        client?.onUnauthorized = { [weak self] in
            self?.signOut(notice: APIError.unauthorized.userMessage)
        }
    }

    /// The app as it runs on a phone.
    static func live() -> AppModel {
        let environment = APIEnvironment.fromLaunchConfiguration()
        let client = APIClient(environment: environment)
        // Filled in below: the profile service asks the model which example to request.
        weak var model: AppModel?
        let services = Services(
            auth: RemoteAuthService(client: client),
            profile: RemoteProfileService(client: client, mockExample: {
                guard let model, model.environment.isMock else { return nil }
                return model.mockProfile.rawValue
            })
        )
        let app = AppModel(
            environment: environment,
            services: services,
            microsoft: MockMicrosoftSignIn(),
            client: client
        )
        model = app
        return app
    }

    /// Opens the app for `token`.
    ///
    /// The profile is waited for, so the first screen already has the right tabs. If it fails, the
    /// token's roles stand in and Perfil offers to try again: refusing entry over the profile would
    /// be worse than showing the tabs the token says. A visitor has no profile to ask for.
    func start(_ token: TokenResponse) async {
        var session = Session(token)
        client?.accessToken = session.accessToken
        var profile = Workspace.ProfileState.none
        if !session.isVisitor {
            do {
                let loaded = try await services.profile.myProfile()
                session.profileRoles = loaded.roles
                profile = .loaded(loaded)
            } catch {
                profile = .failed(error as? APIError ?? .unreadableResponse)
            }
        }
        signedOutNotice = nil
        workspace = Workspace(session: session, profile: profile, services: services)
    }

    func signOut(notice: String? = nil) {
        guard workspace != nil else { return }
        client?.accessToken = nil
        signedOutNotice = notice
        workspace = nil
    }

    func clearSignedOutNotice() {
        signedOutNotice = nil
    }
}

/// The signed-in app: who it is, which tab is showing, and the profile behind both.
@Observable
@MainActor
final class Workspace {
    enum ProfileState: Equatable {
        /// A visitor's pass, which has no profile behind it.
        case none
        case loaded(UserProfile)
        case failed(APIError)
    }

    private(set) var session: Session
    private(set) var profile: ProfileState
    var selectedTab: KAppDestination

    private let services: Services

    init(session: Session, profile: ProfileState, services: Services) {
        self.session = session
        self.services = services
        self.profile = profile
        selectedTab = KAppDestination.visible(to: session.profileRole).contains(.home) ? .home : .map
    }

    /// The tabs of this session's profile role, in bar order.
    var destinations: [KAppDestination] { KAppDestination.visible(to: session.profileRole) }

    func open(_ destination: KAppDestination) {
        guard destinations.contains(destination) else { return }
        selectedTab = destination
    }

    /// Reads the profile again. Its roles replace the session's, so a role an administrator gave
    /// since the sign-in shows up without signing in again.
    func reloadProfile() async {
        guard !session.isVisitor else { return }
        do {
            let loaded = try await services.profile.myProfile()
            profile = .loaded(loaded)
            session.profileRoles = loaded.roles
            if !destinations.contains(selectedTab) { selectedTab = destinations.first ?? .map }
        } catch {
            if case .loaded = profile { return }
            profile = .failed(error as? APIError ?? .unreadableResponse)
        }
    }
}
