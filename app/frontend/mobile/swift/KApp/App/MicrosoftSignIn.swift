import Foundation

/// Microsoft's sign-in: it ends in the ID token KApp exchanges for its own tokens.
///
/// The address and the password are typed into Microsoft's page, never into KApp's.
protocol MicrosoftSignIn {
    /// Whether this is the stand-in for the mocks, which accept any ID token.
    var isFake: Bool { get }

    func idToken() async throws -> String
}

/// The stand-in while the app talks to the Prism mocks: they accept any ID token of the right
/// shape and answer with the contract's example. The sign-in against a real identity provider is
/// #135.
struct MockMicrosoftSignIn: MicrosoftSignIn {
    var isFake: Bool { true }

    func idToken() async throws -> String {
        "mock-id-token-for-the-prism-mocks"
    }
}

/// The examples of `GET /api/users/me` a debug build can ask the mocks for, so the tabs of each
/// profile role can be seen without an account of each kind.
enum MockProfile: String, CaseIterable, Identifiable {
    case student, professor, staffAdmin

    var id: String { rawValue }

    var label: String {
        switch self {
        case .student: "Estudiante"
        case .professor: "Profesor"
        case .staffAdmin: "Administrativo"
        }
    }
}
