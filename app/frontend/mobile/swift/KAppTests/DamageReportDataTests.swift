import XCTest
@testable import KApp

@MainActor
final class DamageReportDataTests: XCTestCase {
    private func service(status: Int, body: String = "{}", headers: [String: String]? = nil) -> RemoteDamageReportService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        RecordingURLProtocol.requests = []
        RecordingURLProtocol.status = status
        RecordingURLProtocol.body = Data(body.utf8)
        RecordingURLProtocol.headers = headers
        return RemoteDamageReportService(client: APIClient(environment: .mock, urlSession: URLSession(configuration: configuration)))
    }

    override func tearDown() { RecordingURLProtocol.headers = nil }

    private let place = #"{"buildingCode":"EC","buildingName":"Edificio Central","floorCode":"P2","floorName":"Piso 2","spaceCode":null,"spaceName":null}"#
    private func report(id: String = "6b1f", status: String = "REPORTED", description: String = "null") -> String {
        #"{"id":"\#(id)","status":"\#(status)","categoryCode":"LIGHTING","categoryName":"Iluminación","place":\#(place),"reportedOn":"2026-12-23","affectedCount":3,"mine":false,"affectedByMe":false,"description":\#(description),"dismissalReason":null}"#
    }

    func testAnotherPersonsUnvalidatedReportHasNoTextAndTheStateIsKnownOrUnknown() async throws {
        let page = try await service(status: 200, body: #"{"items":[\#(report()),\#(report(id: "8a4e", status: "VALIDATED", description: #""Llevan una semana apagadas""#)),\#(report(id: "c1", status: "SOMETHING_NEW"))],"nextCursor":"abc"}"#).reports(filter: ReportFilter(), cursor: nil, limit: 20)
        XCTAssertNil(page.items[0].description)
        XCTAssertEqual(page.items[1].description, "Llevan una semana apagadas")
        XCTAssertEqual(page.items.map(\.state), [.reported, .validated, .unknown])
        XCTAssertEqual(page.nextCursor, "abc")
        XCTAssertTrue(ReportState.inProgress.isOpen)
        XCTAssertFalse(ReportState.dismissed.isOpen)
    }

    func testThePlaceFilterNeverSkipsALevelAndTheCursorGoesBackAsItCame() async throws {
        let s = service(status: 200, body: #"{"items":[],"nextCursor":null}"#)
        _ = try await s.reports(filter: ReportFilter(buildingCode: "EC", floorCode: "P2", spaceCode: "P2-BANOS"), cursor: "x/y=", limit: 20)
        let items = Set(URLComponents(url: RecordingURLProtocol.requests[0].url!, resolvingAgainstBaseURL: false)!.queryItems!.map { "\($0.name)=\($0.value ?? "")" })
        XCTAssertEqual(items, ["limit=20", "buildingCode=EC", "floorCode=P2", "spaceCode=P2-BANOS", "cursor=x/y="])
        _ = try await s.reports(filter: ReportFilter(buildingCode: nil, floorCode: "P2", spaceCode: "A"), cursor: nil, limit: 20)
        let skipped = URLComponents(url: RecordingURLProtocol.requests[1].url!, resolvingAgainstBaseURL: false)!.queryItems!.map(\.name)
        XCTAssertEqual(skipped, ["limit"], "a floor without its building is not asked")
    }

    func testSendingIsA201OnlyAndAReportThatCannotBeReadIsNotSaidToBeSent() async throws {
        let request = CreateReportRequest(categoryCode: "LIGHTING", description: "Llevan una semana apagadas", place: PlaceRequest(buildingCode: "EC", floorCode: "P2"))
        let made = try await service(status: 201, body: report()).create(request)
        XCTAssertEqual(made.id, "6b1f")
        XCTAssertEqual(RecordingURLProtocol.requests[0].httpMethod, "POST")
        XCTAssertEqual(RecordingURLProtocol.requests[0].url?.path, "/api/damage-reports/reports")
        for (status, body) in [(200, report()), (201, "no es json")] {
            do { _ = try await service(status: status, body: body).create(request); XCTFail("\(status)") }
            catch { XCTAssertEqual(error as? DamageReportProblem, .failed) }
        }
    }

    func testJoiningAndLeavingAreIdempotentCallsThatAdoptWhatTheServerSays() async throws {
        let body = #"{"reportId":"6b1f","affectedCount":4,"affectedByMe":true}"#
        let joined = try await service(status: 200, body: body).addMyself(reportId: "6b1f")
        XCTAssertEqual(joined, Affected(reportId: "6b1f", affectedCount: 4, affectedByMe: true))
        XCTAssertEqual(RecordingURLProtocol.requests[0].httpMethod, "PUT")
        XCTAssertEqual(RecordingURLProtocol.requests[0].url?.path, "/api/damage-reports/reports/6b1f/affected")
        _ = try await service(status: 200, body: #"{"reportId":"6b1f","affectedCount":3,"affectedByMe":false}"#).removeMyself(reportId: "6b1f/../x")
        XCTAssertEqual(RecordingURLProtocol.requests[0].httpMethod, "DELETE")
        XCTAssertEqual(RecordingURLProtocol.requests[0].url?.path, "/api/damage-reports/reports/6b1f%2F%2E%2E%2Fx/affected")
    }

    func testEveryRefusalIsItsOwnProblemAndAConflictKeepsTheServersSentence() async {
        let conflict = #"{"message":"Ya tienes un reporte abierto de esta categoría en este lugar."}"#
        let cases: [(Int, String, [String: String]?, DamageReportProblem)] = [
            (409, conflict, nil, .conflict(message: "Ya tienes un reporte abierto de esta categoría en este lugar.")),
            (409, "{}", nil, .conflict(message: nil)),
            (404, "{}", nil, .notFound),
            (429, "{}", ["Retry-After": "3900"], .throttled(retryAfterSeconds: 3900)),
            (503, "{}", ["Retry-After": "1"], .busy(retryAfterSeconds: 1)),
            (503, "{}", nil, .unavailable),
            (403, "{}", nil, .forbidden),
            (401, "{}", nil, .signedOut),
            (500, "{}", nil, .failed),
        ]
        for (status, body, headers, expected) in cases {
            do { _ = try await service(status: status, body: body, headers: headers).addMyself(reportId: "6b1f"); XCTFail("\(status)") }
            catch { XCTAssertEqual(error as? DamageReportProblem, expected, "\(status)") }
        }
        let invalid = #"{"message":"La descripción debe tener entre 10 y 500 caracteres.","details":[{"field":"description","issue":"size"}]}"#
        do { _ = try await service(status: 400, body: invalid).create(CreateReportRequest(categoryCode: "X", description: "corto", place: PlaceRequest(buildingCode: "EC"))); XCTFail() }
        catch { XCTAssertEqual(error as? DamageReportProblem, .invalid(field: "description", message: "La descripción debe tener entre 10 y 500 caracteres.")) }
    }

    func testAListThatCannotBeReadIsNeverAnEmptyList() async {
        do { _ = try await service(status: 404).myReports(cursor: nil, limit: 20); XCTFail() }
        catch { XCTAssertEqual(error as? DamageReportProblem, .unavailable) }
        XCTAssertTrue(DamageReportProblem.offline.outcomeUnknown)
        XCTAssertFalse(DamageReportProblem.conflict(message: nil).outcomeUnknown)
        XCTAssertFalse(DamageReportProblem.throttled(retryAfterSeconds: 5).outcomeUnknown)
    }

    func testWaitsAreSaidInTheUnitAPersonCountsIn() {
        XCTAssertEqual(DamageReportProblem.wait(1), "1 segundo")
        XCTAssertEqual(DamageReportProblem.wait(45), "45 segundos")
        XCTAssertEqual(DamageReportProblem.wait(61), "2 minutos")
        XCTAssertEqual(DamageReportProblem.wait(3540), "59 minutos")
        XCTAssertEqual(DamageReportProblem.wait(3600), "1 h")
        XCTAssertEqual(DamageReportProblem.wait(3900), "1 h 5 min")
        XCTAssertEqual(DamageReportProblem.wait(86_000), "23 h 54 min")
    }

    func testOnlyTheThreeProfileRolesSeeDamageReports() {
        XCTAssertTrue(canUseDamageReports(.student) && canUseDamageReports(.professor) && canUseDamageReports(.staff))
        XCTAssertFalse(canUseDamageReports(nil))
    }
}
