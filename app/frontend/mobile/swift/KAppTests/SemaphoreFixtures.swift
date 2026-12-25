import Foundation
@testable import KApp

/// A semáforo service that answers with what it was given and never reaches a server.
@MainActor
final class StubSemaphore: SemaphoreService {
    var semaphore: Result<StudentSemaphore, APIError> = .failure(.notFound)
    var summary: Result<ProgressSummary, APIError> = .failure(.notFound)
    var eligible: Result<[PensumCourse], APIError> = .success([])
    var pensums: [String: Pensum] = [:]
    var electiveBank: [ElectiveOffering] = []
    var plans: Result<[AcademicPlan], APIError> = .success([])
    /// What `place` and `resetPlacement` were asked, in order: `"F>2"` is a placement, `"F reset"` a reset.
    var writes: [String] = []
    /// How many plans were created, and the error that makes creating or deleting one fail.
    var created = 0
    var planError: APIError?
    /// When set, every write fails with it.
    var writeError: APIError?
    /// Runs inside a write before it answers: a write in flight.
    var inFlight: (() async -> Void)?

    func mySemaphore() async throws -> StudentSemaphore { try semaphore.get() }
    func mySummary() async throws -> ProgressSummary { try summary.get() }
    func myEligible() async throws -> [PensumCourse] { try eligible.get() }
    func pensum(code: String) async throws -> Pensum {
        guard let pensum = pensums[code] else { throw APIError.notFound }
        return pensum
    }
    /// When set, reading the bank fails with it.
    var bankError: APIError?
    func electives(pensumCode: String, period: String?) async throws -> [ElectiveOffering] {
        if let bankError { throw bankError }
        return electiveBank
    }
    func myPlans() async throws -> [AcademicPlan] { try plans.get() }
    func createPlan(name: String, pensumCode: String) async throws -> AcademicPlan {
        if let planError { throw planError }
        created += 1
        return AcademicPlan(id: "plan-1", name: name, pensumCode: pensumCode, primary: true, placements: [])
    }
    func deletePlan(id: String) async throws { if let planError { throw planError } }
    func place(planId: String, itemCode: String, level: Int, electiveSinuCode: String?) async throws -> AcademicPlan {
        writes.append("\(itemCode)>\(level)")
        await inFlight?()
        if let writeError { throw writeError }
        return AcademicPlan(
            id: planId, name: "Mi plan", pensumCode: "1015", primary: true,
            placements: [Placement(
                pensumItemCode: itemCode, plannedLevel: level,
                electiveSinuCode: electiveSinuCode, electiveOffered: electiveSinuCode == nil ? nil : true
            )]
        )
    }
    func resetPlacement(planId: String, itemCode: String) async throws -> AcademicPlan {
        writes.append("\(itemCode) reset")
        await inFlight?()
        if let writeError { throw writeError }
        return AcademicPlan(id: planId, name: "Mi plan", pensumCode: "1015", primary: true, placements: [])
    }
}

/// Answers every request of a test with a fixed status and body, and keeps what was asked.
final class RecordingURLProtocol: URLProtocol {
    nonisolated(unsafe) static var requests: [URLRequest] = []
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var body = Data("{}".utf8)
    nonisolated(unsafe) static var headers: [String: String]?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var seen = request
        if seen.httpBody == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            stream.close()
            seen.httpBody = data
        }
        Self.requests.append(seen)
        let response = HTTPURLResponse(
            url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: Self.headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
