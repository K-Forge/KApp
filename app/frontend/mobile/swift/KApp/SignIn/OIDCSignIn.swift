import AuthenticationServices
import CryptoKit
import Foundation

/// The authorization code flow with PKCE, which is what the fake OIDC server and Microsoft both
/// expect of a public client. The login page opens in the system's sheet; whoever signs in there
/// (`estudiante`, `profesor`, `administrativo`, or any other name for "Sin rol") is who signs in.
/// Mirrors `DevOidc.kt`.
struct OIDCSignIn: MicrosoftSignIn {
    /// The fake server's client id for the mobile apps; auth-service accepts it as an audience.
    static let clientId = "kapp-app-dev"
    static let callbackScheme = "kapp-dev"
    static let redirectURI = "kapp-dev://oidc/callback"

    let issuer: URL
    var urlSession: URLSession = .shared

    var isFake: Bool { false }

    func idToken(authenticate: WebAuthenticate) async throws -> String {
        let discovery: Discovery = try await getJSON(issuer.appending(path: ".well-known/openid-configuration"))
        let verifier = PKCE.verifier()
        let state = PKCE.verifier()

        let callback: URL
        do {
            callback = try await authenticate(
                Self.authorizeURL(discovery.authorizationEndpoint, state: state, verifier: verifier),
                Self.callbackScheme
            )
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            throw MicrosoftSignInError.cancelled
        } catch is CancellationError {
            throw MicrosoftSignInError.cancelled
        } catch {
            throw MicrosoftSignInError.failed
        }
        let code = try Self.code(from: callback, state: state)
        let tokens: TokenAnswer = try await postForm(discovery.tokenEndpoint, [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": Self.redirectURI,
            "client_id": Self.clientId,
            "code_verifier": verifier
        ])
        return tokens.idToken
    }

    static func authorizeURL(_ endpoint: URL, state: String, verifier: String) -> URL {
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: "openid profile email"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: PKCE.challenge(verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        return components.url!
    }

    /// The code in the redirect, once its `state` is the one sent: anything else is not ours.
    static func code(from callback: URL, state: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        guard value("state") == state else { throw MicrosoftSignInError.failed }
        if let error = value("error") {
            throw error == "access_denied" ? MicrosoftSignInError.cancelled : MicrosoftSignInError.failed
        }
        guard let code = value("code") else { throw MicrosoftSignInError.failed }
        return code
    }

    private struct Discovery: Decodable {
        let authorizationEndpoint: URL
        let tokenEndpoint: URL

        enum CodingKeys: String, CodingKey {
            case authorizationEndpoint = "authorization_endpoint"
            case tokenEndpoint = "token_endpoint"
        }
    }

    private struct TokenAnswer: Decodable {
        let idToken: String

        enum CodingKeys: String, CodingKey {
            case idToken = "id_token"
        }
    }

    private func getJSON<T: Decodable>(_ url: URL) async throws -> T {
        try await call(URLRequest(url: url))
    }

    private func postForm<T: Decodable>(_ url: URL, _ fields: [String: String]) async throws -> T {
        var form = URLComponents()
        form.queryItems = fields.map { URLQueryItem(name: $0, value: $1) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        // URLComponents leaves "+" alone, which a form body reads as a space.
        request.httpBody = Data((form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        return try await call(request)
    }

    private func call<T: Decodable>(_ request: URLRequest) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            // Most likely the local stack is not running.
            throw MicrosoftSignInError.unreachable
        }
        guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) == true,
              let decoded = try? JSONDecoder().decode(T.self, from: data)
        else { throw MicrosoftSignInError.failed }
        return decoded
    }
}

/// RFC 7636: a random verifier, and the SHA-256 challenge the server checks it against.
enum PKCE {
    /// 32 random bytes, 43 characters once encoded: the shortest verifier RFC 7636 allows.
    static func verifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    static func challenge(_ verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
