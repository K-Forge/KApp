import Foundation
import MSAL
import OSLog
import UIKit

/// Microsoft's own sign-in, through MSAL (ADR 0003): authorization code with PKCE in the system's web
/// authentication session, for the university's tenant only. It ends in the ID token KApp exchanges at
/// `POST /auth/microsoft`. Mirrors `MsalSignIn` in `MicrosoftSignIn.kt`.
///
/// **Two ways in.** With Microsoft Authenticator installed (`LSApplicationQueriesSchemes` lets MSAL see it) the sign-in
/// goes through it, the broker: the person picks the account there and comes back through the redirect
/// (`handleMSALResponse`, in `KAppApp`). On a phone that never installed it, it is the system's web authentication
/// session. Tried on an iPhone with the Authenticator: it took the broker.
///
/// **KApp keeps nothing of Microsoft's.** MSAL caches the tokens it receives in the keychain; here that cache (the
/// app's own, private group) is emptied as soon as the ID token is in hand, and again before each sign-in, so no
/// Microsoft access token, refresh token or account of KApp's outlives the call. KApp's own session is the only one
/// stored (`KeychainSessionStore`). What the Authenticator itself keeps for the account is its own, outside KApp, and
/// MSAL's documentation does not say whether clearing the app's cache reaches it.
@MainActor
final class MSALMicrosoftSignIn: MicrosoftSignIn {
    /// The one scope ADR 0003 adds to those MSAL asks for by itself (`openid`, `profile`, `offline_access`).
    static let scopes = ["User.Read"]

    private let configuration: BuildConfiguration
    private let bundleIdentifier: String
    private var application: MSALPublicClientApplication?

    var isFake: Bool { false }

    init(configuration: BuildConfiguration, bundleIdentifier: String = Bundle.main.bundleIdentifier ?? "") {
        self.configuration = configuration
        self.bundleIdentifier = bundleIdentifier
    }

    /// `msauth.<bundle identifier>://auth`, the redirect registered for the iOS platform of the app registration.
    /// `Info.plist` declares the same scheme (`Config/KApp-Info.plist`).
    nonisolated static func redirectURI(bundleIdentifier: String) -> String { "msauth.\(bundleIdentifier)://auth" }

    func idToken(authenticate: WebAuthenticate) async throws -> String {
        let application = try makeApplication()
        forgetEveryAccount(of: application)
        defer { forgetEveryAccount(of: application) }

        let result: MSALResult = try await withCheckedThrowingContinuation { continuation in
            guard let presenter = Self.topViewController() else {
                continuation.resume(throwing: MicrosoftSignInError.failed)
                return
            }
            let web = MSALWebviewParameters(authPresentationViewController: presenter)
            // The web path only: a private session, so no other account's cookies are offered and none is left for the
            // next person. Through the Authenticator (the broker) this does not apply: the account is picked there.
            web.webviewType = .authenticationSession
            web.prefersEphemeralWebBrowserSession = true
            let parameters = MSALInteractiveTokenParameters(scopes: Self.scopes, webviewParameters: web)
            parameters.promptType = .selectAccount
            application.acquireToken(with: parameters) { result, error in
                if let result {
                    continuation.resume(returning: result)
                } else {
                    continuation.resume(throwing: error.map(Self.translate) ?? MicrosoftSignInError.failed)
                }
            }
        }
        guard let idToken = result.idToken, !idToken.isEmpty else { throw MicrosoftSignInError.failed }
        return idToken
    }

    private func makeApplication() throws -> MSALPublicClientApplication {
        if let application { return application }
        do {
            // The tenant of the university only: another organisation's account, or a personal one, is refused by
            // Microsoft before KApp sees it.
            let authority = try MSALAADAuthority(
                url: URL(string: "https://login.microsoftonline.com/\(configuration.tenantID)")!
            )
            let config = MSALPublicClientApplicationConfig(
                clientId: configuration.clientID,
                redirectUri: Self.redirectURI(bundleIdentifier: bundleIdentifier),
                authority: authority
            )
            // MSAL's default group, com.microsoft.adalcache, has to be declared in the app's entitlements. KApp shares
            // nothing with other Microsoft apps, so it uses its own private group, "available only to your
            // application" (MSALCacheConfig.h): no Keychain Sharing capability, which a free Apple account may lack.
            config.cacheConfig.keychainSharingGroup = bundleIdentifier
            let created = try MSALPublicClientApplication(configuration: config)
            application = created
            return created
        } catch {
            // The numbers only: no identifier of the registration goes to a log. MSAL needs the app to be signed
            // with a team (-42008 is "Failed to retrieve teamId from keychain", what an unsigned build gets).
            let ns = error as NSError
            Logger(subsystem: "co.edu.konradlorenz.kapp", category: "signin")
                .error("MSAL could not start: code \(ns.code), internal \(String(describing: ns.userInfo[MSALInternalErrorCodeKey]))")
            throw MicrosoftSignInError.failed
        }
    }

    /// Empties MSAL's cache: no account, so no token that could be renewed silently.
    private func forgetEveryAccount(of application: MSALPublicClientApplication) {
        for account in (try? application.allAccounts()) ?? [] {
            try? application.remove(account)
        }
    }

    /// The view controller MSAL presents its session from: the front-most one of the active window.
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.first { $0.activationState == .foregroundActive }?.keyWindow
            ?? scenes.compactMap(\.keyWindow).first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    // MARK: - Errors

    nonisolated private static func translate(_ error: Error) -> MicrosoftSignInError {
        let ns = error as NSError
        let underlying = (ns.userInfo[NSUnderlyingErrorKey] as? NSError).flatMap {
            $0.domain == NSURLErrorDomain ? $0.code : nil
        } ?? (ns.domain == NSURLErrorDomain ? ns.code : nil)
        return classify(
            domain: ns.domain,
            code: ns.code,
            oauthError: ns.userInfo[MSALOAuthErrorKey] as? String,
            urlErrorCode: underlying
        )
    }

    /// What an MSAL error means for the person. Pure, so it is tested without Microsoft.
    nonisolated static func classify(domain: String, code: Int, oauthError: String?, urlErrorCode: Int?) -> MicrosoftSignInError {
        if domain == MSALErrorDomain && code == MSALError.userCanceled.rawValue { return .cancelled }
        if let url = urlErrorCode {
            switch url {
            case NSURLErrorNotConnectedToInternet, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff,
                 NSURLErrorNetworkConnectionLost:
                return .noNetwork
            default:
                return .unreachable
            }
        }
        // Microsoft answered, and said no: another tenant, a blocked account, an app not granted to this person.
        if domain == MSALErrorDomain, oauthError != nil { return .refused }
        return .failed
    }
}
