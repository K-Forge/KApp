import Foundation

/// Opens a sign-in page and answers the URL it redirects back to. In the app it is SwiftUI's
/// `WebAuthenticationSession`, which shows the page in the system's own sheet.
typealias WebAuthenticate = (_ url: URL, _ callbackScheme: String) async throws -> URL

/// Microsoft's sign-in: it ends in the ID token KApp exchanges for its own tokens.
///
/// The address and the password are typed into Microsoft's page, never into KApp's.
@MainActor
protocol MicrosoftSignIn {
    /// Whether this is the stand-in for the mocks, which accept any ID token.
    var isFake: Bool { get }

    /// Runs the sign-in and returns the ID token. Throws `MicrosoftSignInError`.
    func idToken(authenticate: WebAuthenticate) async throws -> String
}

/// How a sign-in can stop short of an ID token.
enum MicrosoftSignInError: Error, Equatable {
    /// The person backed out. Not a failure: nothing is shown.
    case cancelled
    /// The phone has no connection.
    case noNetwork
    /// The identity provider could not be reached, or did not answer.
    case unreachable
    /// The identity provider answered and refused this account.
    case refused
    /// It answered something other than an ID token.
    case failed
}

/// Which sign-in this launch uses.
///
/// Against the mocks, a stand-in. Against the local stack, the fake OIDC server its compose file
/// starts (`app/backend/microservices/fake-oidc/README.md`), at `-KAppOIDCIssuer` or its default.
/// Microsoft itself, through MSAL (`MSALSignIn.swift`), is what a build configured with a tenant and a client id uses (`KAppApp`).
enum MicrosoftSignInChoice {
    static let defaultIssuer = URL(string: "http://localhost:8090/kapp")!

    @MainActor
    static func forLaunch(_ environment: APIEnvironment, defaults: UserDefaults = .standard) -> MicrosoftSignIn {
        if let issuer = defaults.string(forKey: "KAppOIDCIssuer").flatMap(URL.init(string:)) {
            return OIDCSignIn(issuer: issuer)
        }
        return environment.isMock ? MockMicrosoftSignIn() : OIDCSignIn(issuer: defaultIssuer)
    }
}

/// The stand-in while the app talks to the Prism mocks: they accept any ID token of the right
/// shape and answer with the contract's example.
struct MockMicrosoftSignIn: MicrosoftSignIn {
    var isFake: Bool { true }

    func idToken(authenticate: WebAuthenticate) async throws -> String {
        "mock-id-token-for-the-prism-mocks"
    }
}

/// The examples of `GET /api/users/me` a debug build can ask the mocks for, so the tabs of each
/// profile role can be seen without an account of each kind.
enum MockProfile: String, CaseIterable, Identifiable {
    case student, professor, staffAdmin, unassigned

    var id: String { rawValue }

    var label: String {
        switch self {
        case .student: "Estudiante"
        case .professor: "Profesor"
        case .staffAdmin: "Administrativo"
        case .unassigned: "Sin rol"
        }
    }
}
