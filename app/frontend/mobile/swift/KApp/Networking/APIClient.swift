import Foundation

/// Sends requests to the services and turns the answers into models or `APIError`s.
///
/// One client for the whole app. A signed-in call asks `tokens` for an access token that is still
/// good. When the server refuses it with `401` anyway, the client asks for a renewed one and sends
/// the request once more; if there is none, the session is over and the `401` goes through.
@MainActor
final class APIClient {

    let environment: APIEnvironment
    private let urlSession: URLSession
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    /// Where the access tokens come from. Nil while nobody is signed in.
    weak var tokens: AccessTokenProvider?

    init(environment: APIEnvironment, urlSession: URLSession = .shared) {
        self.environment = environment
        self.urlSession = urlSession
    }

    enum Method: String {
        case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE"
    }

    /// A request whose answer has a body.
    func request<Response: Decodable>(
        _ method: Method,
        _ path: String,
        query: [URLQueryItem] = [],
        headers: [String: String] = [:],
        body: (any Encodable)? = nil,
        authenticated: Bool = true
    ) async throws -> Response {
        let data = try await send(
            method, path, query: query, headers: headers, body: body, authenticated: authenticated
        )
        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw APIError.unreadableResponse
        }
    }

    /// A request whose answer is `202` or `204` with nothing worth reading.
    func requestWithoutContent(
        _ method: Method,
        _ path: String,
        body: (any Encodable)? = nil,
        authenticated: Bool = true
    ) async throws {
        _ = try await send(method, path, query: [], headers: [:], body: body, authenticated: authenticated)
    }

    private func send(
        _ method: Method,
        _ path: String,
        query: [URLQueryItem],
        headers: [String: String],
        body: (any Encodable)?,
        authenticated: Bool
    ) async throws -> Data {
        var components = URLComponents(
            url: environment.baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )!
        if !query.isEmpty { components.queryItems = query }

        var request = URLRequest(url: components.url!)
        request.httpMethod = method.rawValue
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        if let body {
            request.httpBody = try encoder.encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        guard authenticated, let token = await tokens?.accessToken() else {
            return try await exchange(request)
        }
        do {
            return try await exchange(request, token: token)
        } catch APIError.unauthorized {
            // Refused although it looked good: renewed once, and the request sent once more.
            guard let renewed = await tokens?.renewAfterRejection(token) else { throw APIError.unauthorized }
            return try await exchange(request, token: renewed)
        }
    }

    private func exchange(_ request: URLRequest, token: String? = nil) async throws -> Data {
        var request = request
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw APIError.offline
        }

        guard let status = (response as? HTTPURLResponse)?.statusCode else {
            throw APIError.unreadableResponse
        }
        guard (200..<300).contains(status) else {
            throw APIError.from(status: status, body: data)
        }
        return data
    }
}

/// Hands out the access tokens signed-in calls carry. `SessionManager` is the one in the app.
@MainActor
protocol AccessTokenProvider: AnyObject {
    /// A token that is still good, renewed first if it is about to expire. Nil with no session.
    func accessToken() async -> String?

    /// The server refused `rejected` with `401`: a token to retry with, or nil to give up.
    func renewAfterRejection(_ rejected: String) async -> String?
}
