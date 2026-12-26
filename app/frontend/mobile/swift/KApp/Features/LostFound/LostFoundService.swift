import Foundation

/// What a member does in lost and found (#380). Every call ends in its answer or exactly one
/// `LostFoundProblem`; none turns a failure into an empty list.
protocol LostFoundService {
    /// `GET /api/lost-and-found/categories`.
    func categories() async throws -> [LostCategory]
    /// `GET /api/lost-and-found/items`: the objects in storage, newest first. `cursor` goes back exactly as it came.
    func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage
    /// `POST /items/{itemId}/claims`: `201` with the pending claim.
    func claim(itemId: String, description: String) async throws -> MyClaim
    /// `GET /me/claims`: the caller's claims, newest first.
    func myClaims(cursor: String?, limit: Int) async throws -> MyClaimPage
    /// `POST /me/claims/{claimId}/cancel`: withdraws a pending or confirmed claim.
    func cancel(claimId: String) async throws -> MyClaim
    /// `POST /me/claims/{claimId}/delivery-code`: the code, only for a `201`. A `409` means the claim is not confirmed.
    func issueDeliveryCode(claimId: String) async throws -> IssuedCode
    /// `POST /items`: the object is in storage only with a `201`. A `403` is the code's (one body for wrong, expired and used).
    func handIn(_ request: HandInRequest) async throws -> HandedInItem
    /// `GET /me/handed-in`: what the caller handed in, newest first.
    func myHandIns(cursor: String?, limit: Int) async throws -> HandedInPage
}

/// A service that does not do this: said as not available, never as a success. Test doubles only implement what they use.
extension LostFoundService {
    func claim(itemId: String, description: String) async throws -> MyClaim { throw LostFoundProblem.unavailable }
    func myClaims(cursor: String?, limit: Int) async throws -> MyClaimPage { throw LostFoundProblem.unavailable }
    func cancel(claimId: String) async throws -> MyClaim { throw LostFoundProblem.unavailable }
    func issueDeliveryCode(claimId: String) async throws -> IssuedCode { throw LostFoundProblem.unavailable }
    func handIn(_ request: HandInRequest) async throws -> HandedInItem { throw LostFoundProblem.unavailable }
    func myHandIns(cursor: String?, limit: Int) async throws -> HandedInPage { throw LostFoundProblem.unavailable }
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

    func claim(itemId: String, description: String) async throws -> MyClaim {
        try await send(.post, "api/lost-and-found/items/\(Self.safe(itemId))/claims", body: ClaimRequest(description: description))
    }

    func myClaims(cursor: String?, limit: Int = RemoteLostFoundService.pageSize) async throws -> MyClaimPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        return try await read("api/lost-and-found/me/claims", query)
    }

    func cancel(claimId: String) async throws -> MyClaim {
        try await send(.post, "api/lost-and-found/me/claims/\(Self.safe(claimId))/cancel")
    }

    private struct DeliveryCodeBody: Decodable {
        let code: String
        let expiresAt: String
    }

    func issueDeliveryCode(claimId: String) async throws -> IssuedCode {
        let answer: RawResponse
        do {
            answer = try await client.rawRequest(.post, "api/lost-and-found/me/claims/\(Self.safe(claimId))/delivery-code")
        } catch {
            throw LostFoundProblem.offline
        }
        // The contract shows a code only for a 201: any other answer, a 200 too, is no code.
        guard answer.status == 201 else {
            if (200..<300).contains(answer.status) { throw LostFoundProblem.failed }
            throw LostFoundProblem.of(status: answer.status, retryAfter: answer.retryAfter, body: answer.data)
        }
        guard let body = try? JSONDecoder().decode(DeliveryCodeBody.self, from: answer.data), !body.code.isEmpty else {
            throw LostFoundProblem.failed
        }
        return IssuedCode(code: body.code, expiresAt: LostFoundDates.iso(body.expiresAt), serverTime: answer.date.flatMap(LostFoundDates.http))
    }

    func handIn(_ request: HandInRequest) async throws -> HandedInItem {
        try await send(.post, "api/lost-and-found/items", body: request, codeRefusal: true)
    }

    func myHandIns(cursor: String?, limit: Int = RemoteLostFoundService.pageSize) async throws -> HandedInPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        return try await read("api/lost-and-found/me/handed-in", query)
    }

    /// An id from the API goes into a path: one with a slash or anything else odd never reaches it.
    private static func safe(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_"))) ?? ""
    }

    /// A write: a status of the contract is its own problem, and a call whose answer never came is `offline`,
    /// which the caller reads as "may have been applied".
    private func send<Response: Decodable>(_ method: APIClient.Method, _ path: String, body: (any Encodable)? = nil, codeRefusal: Bool = false) async throws -> Response {
        let answer: RawResponse
        do {
            answer = try await client.rawRequest(method, path, body: body)
        } catch {
            throw LostFoundProblem.offline
        }
        guard (200..<300).contains(answer.status) else {
            throw LostFoundProblem.of(status: answer.status, retryAfter: answer.retryAfter, body: answer.data, codeRefusal: codeRefusal)
        }
        // A 2xx that cannot be read says nothing about whether it was applied.
        do { return try JSONDecoder().decode(Response.self, from: answer.data) } catch { throw LostFoundProblem.failed }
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
