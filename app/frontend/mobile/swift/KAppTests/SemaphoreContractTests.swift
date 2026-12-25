import XCTest
@testable import KApp

/// The JSON of docs/api/semaphore.openapi.yaml 2.0.2, as it arrives, and the requests the service
/// makes from it. The same bodies the Kotlin client reads (SemaphoreContractTest).
@MainActor
final class SemaphoreContractTests: XCTestCase {

    private let decoder = JSONDecoder()

    // MARK: Decoding

    func testAPensumKeepsHalfHoursNullCodesAndPrerequisitesOfASlot() throws {
        let json = """
        {"pensumCode":"1015","programCode":"506","programName":"Ingeniería de Sistemas",
         "faculty":"Facultad de Matemáticas e Ingenierías","reform":"Plan de estudios 2019-1",
         "status":"ACTIVE","totalCredits":143,"totalHours":194,"levels":9,
         "areas":[{"code":"ISA","name":"Ingeniería Aplicada","color":"#539392","credits":67,"hours":80.5}],
         "courses":[
          {"pensumItemCode":"59035","sinuCode":"59035","name":"Desarrollo de Aplicaciones Móviles",
           "level":8,"credits":3,"weeklyHours":4.5,"totalHours":72,"area":"ISA",
           "isElectiveSlot":false,"prerequisites":["48022"]},
          {"pensumItemCode":"E-801","sinuCode":null,"name":"Electiva Profesional I",
           "level":8,"credits":3,"weeklyHours":3,"totalHours":48,"area":"ISA",
           "isElectiveSlot":true,"prerequisites":[]},
          {"pensumItemCode":"59099","sinuCode":"59099","name":"Proyecto",
           "level":9,"credits":4,"weeklyHours":4,"totalHours":64,"area":"ISA",
           "isElectiveSlot":false,"prerequisites":["E-801","59035"]}]}
        """
        let pensum = try decoder.decode(Pensum.self, from: Data(json.utf8))
        XCTAssertEqual(pensum.levels, 9)
        XCTAssertEqual(pensum.areas[0].color, "#539392")
        XCTAssertEqual(pensum.courses[0].weeklyHours, 4.5)
        XCTAssertNil(pensum.courses[1].sinuCode)
        XCTAssertTrue(pensum.courses[1].isElectiveSlot)
        // An elective slot can be a prerequisite since 2.0.2: it is named by its item code.
        XCTAssertEqual(pensum.courses[2].prerequisites, ["E-801", "59035"])
    }

    func testASemaphoreKeepsAStatusThisBuildDoesNotKnow() throws {
        let json = """
        {"userId":"507f1f77bcf86cd799439011","programCode":"506","pensumCode":"1015",
         "currentLevel":8,"source":"TEST","readAt":"2026-10-05T14:32:11Z","courses":[
          {"pensumItemCode":"48022","status":"PASSED","sinuStatus":"APROBADA","period":"20252",
           "grade":42,"resolvedSinuCode":null,"resolvedName":null},
          {"pensumItemCode":"E-801","status":"IN_PROGRESS","sinuStatus":"MATRICULADA","period":"20262",
           "grade":null,"resolvedSinuCode":"59211","resolvedName":"Computación en la Nube"},
          {"pensumItemCode":"59035","status":"CONVALIDADA","sinuStatus":"CONVALIDADA","period":null,
           "grade":null,"resolvedSinuCode":null,"resolvedName":null}]}
        """
        let semaphore = try decoder.decode(StudentSemaphore.self, from: Data(json.utf8))
        XCTAssertTrue(semaphore.isTest)
        XCTAssertEqual(semaphore.courses[0].grade, 42)
        XCTAssertEqual(semaphore.courses[1].resolvedName, "Computación en la Nube")
        XCTAssertEqual(CourseStatus(rawStatus: semaphore.courses[0].status), .passed)
        XCTAssertEqual(CourseStatus(rawStatus: semaphore.courses[1].status), .inProgress)
        XCTAssertEqual(CourseStatus(rawStatus: semaphore.courses[2].status), .unknown)
        XCTAssertEqual(semaphore.courses[2].sinuStatus, "CONVALIDADA")
    }

    func testEveryKnownStatusIsRead() {
        let read = ["PASSED", "IN_PROGRESS", "PENDING", "FAILED", "POSTPONED"].map(CourseStatus.init(rawStatus:))
        XCTAssertEqual(read, [.passed, .inProgress, .pending, .failed, .postponed])
    }

    func testASummaryIgnoresTheAreaBreakdownItDoesNotRead() throws {
        let json = """
        {"creditsPassed":112,"creditsInProgress":8,"creditsRemaining":23,"totalCredits":143,
         "percentComplete":78.3,"byArea":[{"area":"CB","creditsPassed":30,"creditsTotal":36}],
         "currentLevel":8}
        """
        let summary = try decoder.decode(ProgressSummary.self, from: Data(json.utf8))
        XCTAssertEqual(summary.creditsRemaining, 23)
        XCTAssertEqual(summary.percentComplete, 78.3, accuracy: 0.001)
    }

    func testAnElectiveOfferingWithNoSlotsFillsAny() throws {
        let json = #"[{"sinuCode":"59211","name":"Computación en la Nube","credits":3,"weeklyHours":3,"slots":[]}]"#
        let bank = try decoder.decode([ElectiveOffering].self, from: Data(json.utf8))
        XCTAssertTrue(bank[0].slots.isEmpty)
    }

    func testAPlanKeepsOnlyWhatMovedAndWhetherTheElectiveIsOffered() throws {
        let json = """
        {"id":"66f0a1c2e4b0a91d3c5e7f21","name":"Mi plan","pensumCode":"1015","primary":true,
         "placements":[
          {"pensumItemCode":"59098","plannedLevel":9,"electiveSinuCode":null,"electiveOffered":null},
          {"pensumItemCode":"E-801","plannedLevel":8,"electiveSinuCode":"59211","electiveOffered":false}],
         "createdAt":"2026-10-05T14:32:11Z","updatedAt":"2026-10-06T09:00:00Z"}
        """
        let plan = try decoder.decode(AcademicPlan.self, from: Data(json.utf8))
        XCTAssertTrue(plan.primary)
        XCTAssertEqual(plan.placements[0].plannedLevel, 9)
        XCTAssertNil(plan.placements[0].electiveOffered)
        XCTAssertEqual(plan.placements[1].electiveOffered, false)
    }

    // MARK: Requests

    private func service(status: Int = 200, body: String = "{}") -> RemoteSemaphoreService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        RecordingURLProtocol.requests = []
        RecordingURLProtocol.status = status
        RecordingURLProtocol.body = Data(body.utf8)
        return RemoteSemaphoreService(
            client: APIClient(environment: .mock, urlSession: URLSession(configuration: configuration))
        )
    }

    private let plan = #"{"id":"p1","name":"Mi plan","pensumCode":"1015","primary":true,"placements":[]}"#

    func testPlacingAnItemIsOnePutWithTheLevelAndAnExplicitNullElective() async throws {
        let service = service(body: plan)
        _ = try await service.place(planId: "p1", itemCode: "59098", level: 9, electiveSinuCode: nil)
        let request = try XCTUnwrap(RecordingURLProtocol.requests.first)
        XCTAssertEqual(RecordingURLProtocol.requests.count, 1)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.path, "/api/semaphore/me/plans/p1/placements/59098")
        let body = try XCTUnwrap(request.httpBody)
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(sent["plannedLevel"] as? Int, 9)
        XCTAssertTrue(sent.keys.contains("electiveSinuCode"))
        XCTAssertTrue(sent["electiveSinuCode"] is NSNull)
    }

    func testResettingAPlacementIsADeleteOfThatItem() async throws {
        let service = service(body: plan)
        _ = try await service.resetPlacement(planId: "p1", itemCode: "59098")
        let request = try XCTUnwrap(RecordingURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "DELETE")
        XCTAssertEqual(request.url?.path, "/api/semaphore/me/plans/p1/placements/59098")
    }

    func testDeletingAPlanAcceptsTheEmpty204() async throws {
        let service = service(status: 204, body: "")
        try await service.deletePlan(id: "p1")
        XCTAssertEqual(RecordingURLProtocol.requests.first?.httpMethod, "DELETE")
        XCTAssertEqual(RecordingURLProtocol.requests.first?.url?.path, "/api/semaphore/me/plans/p1")
    }

    func testElectivesAskForThePeriodOnlyWhenGiven() async throws {
        let service = service(body: "[]")
        _ = try await service.electives(pensumCode: "1015", period: nil)
        _ = try await service.electives(pensumCode: "1015", period: "20262")
        XCTAssertNil(RecordingURLProtocol.requests[0].url?.query)
        XCTAssertEqual(RecordingURLProtocol.requests[1].url?.query, "period=20262")
        XCTAssertEqual(RecordingURLProtocol.requests[1].url?.path, "/api/catalog/pensums/1015/electives")
    }

    func testAnIdWithASlashNeverReachesThePath() async {
        let service = service(body: plan)
        do {
            _ = try await service.resetPlacement(planId: "p1", itemCode: "../me")
            XCTFail("an item code with a slash must be refused")
        } catch {
            XCTAssertEqual(error as? APIError, .badRequest(nil))
        }
        XCTAssertTrue(RecordingURLProtocol.requests.isEmpty)
    }
}
