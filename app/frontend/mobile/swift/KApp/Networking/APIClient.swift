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
        let (data, _) = try await send(
            method, path, query: query, headers: headers, body: body, authenticated: authenticated
        )
        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw APIError.unreadableResponse
        }
    }

    /// A read the client already holds a copy of, asked with `If-None-Match` (map 3.6). `304` is
    /// `.notModified`, not an error: the copy held is still the answer. A `200` brings the new
    /// answer and the `ETag` it carries, if any.
    func conditionalRequest<Response: Decodable>(
        _ path: String, etag: String?, authenticated: Bool = true
    ) async throws -> Conditional<Response> {
        let (data, http) = try await send(
            .get, path, query: [], headers: etag.map { ["If-None-Match": $0] } ?? [:], body: nil,
            authenticated: authenticated, acceptNotModified: true
        )
        if http.statusCode == 304 { return .notModified }
        do {
            return .fresh(try decoder.decode(Response.self, from: data), etag: http.value(forHTTPHeaderField: "ETag"))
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

    /// A request whose status the caller reads itself, for a service whose refusals depend on headers
    /// (`Retry-After`) or whose statuses mean more than `APIError` keeps apart (lost and found, #380).
    /// Only a request that never got an answer throws (`offline`); a refused token is renewed once,
    /// as in every other call.
    func rawRequest(
        _ method: Method,
        _ path: String,
        query: [URLQueryItem] = [],
        body: (any Encodable)? = nil,
        authenticated: Bool = true
    ) async throws -> RawResponse {
        let (data, http) = try await send(method, path, query: query, headers: [:], body: body, authenticated: authenticated, passStatus: true)
        return RawResponse(status: http.statusCode, data: data, retryAfter: http.value(forHTTPHeaderField: "Retry-After"), date: http.value(forHTTPHeaderField: "Date"))
    }

    private func send(
        _ method: Method,
        _ path: String,
        query: [URLQueryItem],
        headers: [String: String],
        body: (any Encodable)?,
        authenticated: Bool,
        acceptNotModified: Bool = false,
        passStatus: Bool = false
    ) async throws -> (Data, HTTPURLResponse) {
        var components = URLComponents(
            url: environment.baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )!
        if !query.isEmpty { components.queryItems = query }

        var request = URLRequest(url: components.url!)
        request.httpMethod = method.rawValue
        request.timeoutInterval = 15
        // A read asked with If-None-Match decides for itself whether its copy is current: one the
        // system saved on disk must never pass for freshly read (`FloorReading.savedAt` depends on it).
        if acceptNotModified { request.cachePolicy = .reloadIgnoringLocalCacheData }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        if let body {
            request.httpBody = try encoder.encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        guard authenticated, let token = await tokens?.accessToken() else {
            return try await exchange(request, acceptNotModified: acceptNotModified, passStatus: passStatus)
        }
        let answer: (Data, HTTPURLResponse)
        do {
            answer = try await exchange(request, token: token, acceptNotModified: acceptNotModified, passStatus: passStatus)
        } catch APIError.unauthorized {
            // Refused although it looked good: renewed once, and the request sent once more.
            guard let renewed = await tokens?.renewAfterRejection(token) else { throw APIError.unauthorized }
            return try await exchange(request, token: renewed, acceptNotModified: acceptNotModified, passStatus: passStatus)
        }
        guard passStatus, answer.1.statusCode == 401 else { return answer }
        // A caller that reads the status itself still gets the renewal; with none, the answer it already has,
        // not a second send (a write must never go twice).
        guard let renewed = await tokens?.renewAfterRejection(token) else { return answer }
        return try await exchange(request, token: renewed, acceptNotModified: acceptNotModified, passStatus: true)
    }

    private func exchange(
        _ request: URLRequest, token: String? = nil, acceptNotModified: Bool = false, passStatus: Bool = false
    ) async throws -> (Data, HTTPURLResponse) {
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

        guard let http = response as? HTTPURLResponse else {
            throw APIError.unreadableResponse
        }
        let status = http.statusCode
        guard passStatus || (200..<300).contains(status) || (acceptNotModified && status == 304) else {
            throw APIError.from(status: status, body: data)
        }
        return (data, http)
    }
}

/// An answer whose status the caller reads: what `rawRequest` gives back.
struct RawResponse {
    let status: Int
    let data: Data
    /// The `Retry-After` header as sent, or nil.
    let retryAfter: String?
    /// The `Date` header as sent: the server's clock, which a time limit is measured against.
    let date: String?
}

/// The answer to a read asked with `If-None-Match`.
enum Conditional<Value> {
    /// `304`: what the client holds is still current.
    case notModified
    /// `200`: the answer, and its `ETag` when the server sent one.
    case fresh(Value, etag: String?)
}

/// Hands out the access tokens signed-in calls carry. `SessionManager` is the one in the app.
@MainActor
protocol AccessTokenProvider: AnyObject {
    /// A token that is still good, renewed first if it is about to expire. Nil with no session.
    func accessToken() async -> String?

    /// The server refused `rejected` with `401`: a token to retry with, or nil to give up.
    func renewAfterRejection(_ rejected: String) async -> String?
}
