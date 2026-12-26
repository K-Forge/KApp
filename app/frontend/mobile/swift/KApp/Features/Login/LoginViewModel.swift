import Foundation
import Observation

/// What the sign-in can end in, short of getting in. Each one has its own message.
enum SignInError: Equatable {
    /// `401` from `/auth/microsoft`: KApp did not accept the ID token.
    case rejected
    /// `403`: the account exists and is deactivated.
    case deactivated
    /// The phone has no connection.
    case noNetwork
    /// Microsoft answered and refused the account: another organisation's, or one it blocks.
    case microsoftRefused
    /// Nothing answered.
    case offline
    /// Anything else.
    case failed

    init(_ error: Error) {
        if let signIn = error as? MicrosoftSignInError {
            switch signIn {
            case .noNetwork: self = .noNetwork
            case .refused: self = .microsoftRefused
            case .unreachable: self = .offline
            case .cancelled, .failed: self = .failed
            }
            return
        }
        switch error as? APIError {
        case .unauthorized: self = .rejected
        case .forbidden: self = .deactivated
        case .offline: self = .offline
        default: self = .failed
        }
    }

    var message: String {
        switch self {
        case .rejected: "Microsoft no pudo confirmar tu cuenta. Inténtalo de nuevo."
        case .deactivated: "Tu cuenta de KApp está desactivada."
        case .noNetwork: "Sin conexión a internet. Conéctate e inténtalo otra vez."
        case .microsoftRefused: "Microsoft no aceptó esta cuenta. Ingresa con tu cuenta de la Konrad Lorenz."
        case .offline: "No pudimos conectar con el servidor. Revisa tu conexión e inténtalo otra vez."
        case .failed: "No pudimos completar el ingreso. Inténtalo otra vez."
        }
    }
}

/// Microsoft's sign-in, its ID token to `POST /auth/microsoft`, then the profile, whose roles
/// decide the tabs. Mirrors `ui/login/LoginViewModel.kt`.
@Observable
@MainActor
final class LoginViewModel {
    private(set) var signingIn = false
    /// The last attempt's failure, until the next one starts.
    private(set) var error: SignInError?

    private let app: AppModel

    init(app: AppModel) {
        self.app = app
    }

    /// Only offered when the sign-in is the stand-in, which is when the mocks answer.
    var offersMockProfiles: Bool { app.microsoft.isFake && app.environment.isMock }

    /// `authenticate` shows Microsoft's page (or the fake OIDC server's) and returns the callback.
    func signIn(authenticate: WebAuthenticate) async {
        guard !signingIn else { return }
        error = nil
        signingIn = true
        defer { signingIn = false }
        do {
            let idToken = try await app.microsoft.idToken(authenticate: authenticate)
            let token = try await app.services.auth.signInWithMicrosoft(idToken: idToken)
            await app.start(token)
        } catch MicrosoftSignInError.cancelled {
            // Closing Microsoft's page is a choice, not a failure.
        } catch {
            self.error = SignInError(error)
        }
    }
}
