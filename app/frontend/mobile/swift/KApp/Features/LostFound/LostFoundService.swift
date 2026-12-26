import Foundation

/// What a member does in lost and found (#380). Every call ends in its answer or exactly one
/// `LostFoundProblem`; none turns a failure into an empty list.
protocol LostFoundService {
    /// `GET /api/lost-and-found/categories`.
    func categories() async throws -> [LostCategory]
    /// `GET /api/lost-and-found/items`: the objects in storage, newest first. `cursor` goes back exactly as it came.
    func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage
}

/// Who sees lost and found: the three profile roles the contract admits. A visitor has no account, and
/// an account with no role sees the map and the profile only; both are refused with `403`, so the app
/// does not offer what it knows will be refused. A role this build does not know gets the safe answer.
func canUseLostAndFound(_ role: ProfileRole?) -> Bool {
    role == .student || role == .professor || role == .staff
}

struct RemoteLostFoundService: LostFoundService {
    let client: APIClient
    static let pageSize = 20

    func categories() async throws -> [LostCategory] {
        let list: LostCategoryList = try await read("api/lost-and-found/categories", [])
        return list.items
    }

    func items(filter: ItemFilter, cursor: String?, limit: Int = RemoteLostFoundService.pageSize) async throws -> PublicItemPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let code = filter.categoryCode { query.append(URLQueryItem(name: "categoryCode", value: code)) }
        if let code = filter.buildingCode { query.append(URLQueryItem(name: "buildingCode", value: code)) }
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        return try await read("api/lost-and-found/items", query)
    }

    /// A read of a list: a `404` of the whole route is the service not being there.
    private func read<Response: Decodable>(_ path: String, _ query: [URLQueryItem]) async throws -> Response {
        let answer: RawResponse
        do {
            answer = try await client.rawRequest(.get, path, query: query)
        } catch {
            throw LostFoundProblem.offline
        }
        guard (200..<300).contains(answer.status) else {
            throw LostFoundProblem.of(status: answer.status, retryAfter: answer.retryAfter, body: answer.data, listing: true)
        }
        do { return try JSONDecoder().decode(Response.self, from: answer.data) } catch { throw LostFoundProblem.failed }
    }
}
