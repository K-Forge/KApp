import Foundation

/// What a member does in damage reports (#417). Every call ends in its answer or exactly one `DamageReportProblem`;
/// none turns a failure into an empty list.
protocol DamageReportService {
    /// `GET /api/damage-reports/categories`.
    func categories() async throws -> [DamageCategory]
    /// `GET /reports`: the open reports at or below the place, newest first. `cursor` goes back exactly as it came.
    func reports(filter: ReportFilter, cursor: String?, limit: Int) async throws -> DamageReportPage
    /// `GET /me/reports`: the caller's own reports in any state, newest first.
    func myReports(cursor: String?, limit: Int) async throws -> DamageReportPage
    /// `POST /reports`: sent only with a `201`.
    func create(_ request: CreateReportRequest) async throws -> DamageReport
    /// `PUT /reports/{id}/affected`: idempotent, always `200` with the new count and mark.
    func addMyself(reportId: String) async throws -> Affected
    /// `DELETE /reports/{id}/affected`: idempotent too.
    func removeMyself(reportId: String) async throws -> Affected
    /// `POST /reports/{id}/withdraw`: only the author, only while `REPORTED` and with nobody else on it.
    func withdraw(reportId: String) async throws -> DamageReport
}

/// A service that does not do this: said as not available, never as a success. Test doubles only implement what they use.
extension DamageReportService {
    func categories() async throws -> [DamageCategory] { throw DamageReportProblem.unavailable }
    func reports(filter: ReportFilter, cursor: String?, limit: Int) async throws -> DamageReportPage { throw DamageReportProblem.unavailable }
    func myReports(cursor: String?, limit: Int) async throws -> DamageReportPage { throw DamageReportProblem.unavailable }
    func create(_ request: CreateReportRequest) async throws -> DamageReport { throw DamageReportProblem.unavailable }
    func addMyself(reportId: String) async throws -> Affected { throw DamageReportProblem.unavailable }
    func removeMyself(reportId: String) async throws -> Affected { throw DamageReportProblem.unavailable }
    func withdraw(reportId: String) async throws -> DamageReport { throw DamageReportProblem.unavailable }
}

/// Who sees damage reports: student, professor and staff. A visitor and an account with no role are refused with `403`,
/// so the app does not offer what it knows will be refused. Maintenance has its own routes and is not a member here.
func canUseDamageReports(_ role: ProfileRole?) -> Bool {
    role == .student || role == .professor || role == .staff
}

struct RemoteDamageReportService: DamageReportService {
    let client: APIClient
    static let pageSize = 20
    private static let base = "api/damage-reports"

    func categories() async throws -> [DamageCategory] {
        let list: DamageCategoryList = try await read("\(Self.base)/categories", [])
        return list.items
    }

    func reports(filter: ReportFilter, cursor: String?, limit: Int = RemoteDamageReportService.pageSize) async throws -> DamageReportPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        // The contract needs a building for a floor and a floor for a space: a place that skips one is never asked.
        if let building = filter.buildingCode {
            query.append(URLQueryItem(name: "buildingCode", value: building))
            if let floor = filter.floorCode {
                query.append(URLQueryItem(name: "floorCode", value: floor))
                if let space = filter.spaceCode { query.append(URLQueryItem(name: "spaceCode", value: space)) }
            }
        }
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        return try await read("\(Self.base)/reports", query)
    }

    func myReports(cursor: String?, limit: Int = RemoteDamageReportService.pageSize) async throws -> DamageReportPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        return try await read("\(Self.base)/me/reports", query)
    }

    func create(_ request: CreateReportRequest) async throws -> DamageReport {
        try await send(.post, "\(Self.base)/reports", body: request, success: 201)
    }

    func addMyself(reportId: String) async throws -> Affected {
        try await send(.put, "\(Self.base)/reports/\(Self.safe(reportId))/affected")
    }

    func removeMyself(reportId: String) async throws -> Affected {
        try await send(.delete, "\(Self.base)/reports/\(Self.safe(reportId))/affected")
    }

    func withdraw(reportId: String) async throws -> DamageReport {
        try await send(.post, "\(Self.base)/reports/\(Self.safe(reportId))/withdraw")
    }

    /// An id from the API goes into a path: one with a slash or anything else odd never reaches it.
    private static func safe(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_"))) ?? ""
    }

    /// A write: a call whose answer never came is `offline`, which the caller reads as "may have been applied".
    /// With `success`, only that status is taken for done (a `200` where a `201` is promised is not a created report).
    private func send<Response: Decodable>(_ method: APIClient.Method, _ path: String, body: (any Encodable)? = nil, success: Int? = nil) async throws -> Response {
        let answer: RawResponse
        do { answer = try await client.rawRequest(method, path, body: body) } catch { throw DamageReportProblem.offline }
        guard (200..<300).contains(answer.status) else {
            throw DamageReportProblem.of(status: answer.status, retryAfter: answer.retryAfter, body: answer.data)
        }
        if let success, answer.status != success { throw DamageReportProblem.failed }
        do { return try JSONDecoder().decode(Response.self, from: answer.data) } catch { throw DamageReportProblem.failed }
    }

    /// A read of a list: a `404` of the whole route is the service not being there.
    private func read<Response: Decodable>(_ path: String, _ query: [URLQueryItem]) async throws -> Response {
        let answer: RawResponse
        do { answer = try await client.rawRequest(.get, path, query: query) } catch { throw DamageReportProblem.offline }
        guard (200..<300).contains(answer.status) else {
            throw DamageReportProblem.of(status: answer.status, retryAfter: answer.retryAfter, body: answer.data, listing: true)
        }
        do { return try JSONDecoder().decode(Response.self, from: answer.data) } catch { throw DamageReportProblem.failed }
    }
}
