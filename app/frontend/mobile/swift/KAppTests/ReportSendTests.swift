import XCTest
@testable import KApp

@MainActor
final class ReportSendTests: XCTestCase {
    private final class Service: DamageReportService, @unchecked Sendable {
        var createAnswer: Result<DamageReport, DamageReportProblem> = .failure(.offline)
        var lists: [Result<[DamageReport], DamageReportProblem>] = [.success([])]
        private(set) var createCalls = 0
        private var reads = 0
        func create(_ request: CreateReportRequest) async throws -> DamageReport { createCalls += 1; return try createAnswer.get() }
        func myReports(cursor: String?, limit: Int) async throws -> DamageReportPage {
            let index = reads
            reads += 1
            return DamageReportPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: nil)
        }
    }

    private static let place = LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: "P2", floorName: "Piso 2", spaceCode: nil, spaceName: nil)
    private func report(_ id: String) -> DamageReport {
        DamageReport(id: id, status: "REPORTED", categoryCode: "LIGHTING", categoryName: "Iluminación", place: Self.place, reportedOn: "2026-12-23", affectedCount: 1, mine: true, affectedByMe: true, description: "Lámparas apagadas", dismissalReason: nil)
    }
    private func form(_ change: (inout ReportForm) -> Void = { _ in }) -> ReportForm {
        var form = ReportForm(categoryCode: "LIGHTING", description: "Las lámparas del pasillo llevan una semana apagadas", buildingCode: "EC", floorCode: "P2")
        change(&form)
        return form
    }

    func testTheFormIsCheckedBeforeAnythingIsSent() async {
        XCTAssertTrue(form().issues().isEmpty)
        XCTAssertEqual(ReportForm().issues(), [.category: .categoryMissing, .description: .descriptionShort, .place: .placeMissing])
        XCTAssertEqual(form { $0.description = "  corto   " }.issues(), [.description: .descriptionShort], "trimmed before counting")
        XCTAssertEqual(form { $0.description = String(repeating: "😀", count: 251) }.issues(), [.description: .descriptionLong], "UTF-16 units")
        XCTAssertEqual(form { $0.floorCode = nil; $0.spaceCode = "A" }.issues(), [.place: .placeMissing])
        let service = Service()
        let model = ReportSendModel(service: service)
        await model.send(ReportForm())
        XCTAssertEqual(service.createCalls, 0)
    }

    func testIfMyReportsCannotBeReadNothingIsSent() async {
        let service = Service()
        service.lists = [.failure(.offline)]
        let model = ReportSendModel(service: service)
        await model.send(form())
        XCTAssertEqual(model.state, .editing(problem: .offline))
        XCTAssertEqual(service.createCalls, 0)
    }

    func testASentReportKeepsWhatTheServerCreated() async {
        let service = Service()
        service.createAnswer = .success(report("new"))
        let model = ReportSendModel(service: service)
        await model.send(form())
        XCTAssertEqual(model.state, .sent)
        XCTAssertEqual(model.created?.id, "new")
    }

    func testALostAnswerIsConfirmedByANewIdAndNeverAssumed() async {
        let arrived = Service()
        arrived.lists = [.success([report("old")]), .success([report("new"), report("old")])]
        let a = ReportSendModel(service: arrived)
        await a.send(form())
        XCTAssertEqual(a.state, .sent)

        let missing = Service()
        missing.lists = [.success([report("old")]), .success([report("old")])]
        let b = ReportSendModel(service: missing)
        await b.send(form())
        XCTAssertEqual(b.state, .notSent)

        let unread = Service()
        unread.lists = [.success([report("old")]), .failure(.offline)]
        let c = ReportSendModel(service: unread)
        await c.send(form())
        XCTAssertEqual(c.state, .unsure)
    }

    func testFromUnsureNothingIsSentAndRecheckOnlyReads() async {
        let service = Service()
        service.lists = [.success([report("old")]), .failure(.offline), .success([report("new"), report("old")])]
        let model = ReportSendModel(service: service)
        await model.send(form())
        XCTAssertEqual(model.state, .unsure)
        await model.send(form())
        XCTAssertEqual(service.createCalls, 1, "unsure never resends")
        await model.recheck()
        XCTAssertEqual(model.state, .sent)
        XCTAssertEqual(service.createCalls, 1, "recheck never posts")
    }

    func testAResendWhoseReadShowsTheLateArrivalIsSentWithoutASecondPost() async {
        let service = Service()
        service.lists = [.success([report("old")]), .success([report("old")]), .success([report("late"), report("old")])]
        let model = ReportSendModel(service: service)
        await model.send(form())
        XCTAssertEqual(model.state, .notSent)
        await model.send(form())
        XCTAssertEqual(model.state, .sent)
        XCTAssertEqual(service.createCalls, 1)
    }

    func testAConflictKeepsTheServersSentenceAndChangingTheFormBringsSendBack() async {
        let service = Service()
        service.createAnswer = .failure(.conflict(message: "Ya tienes un reporte abierto de esta categoría en este lugar."))
        let model = ReportSendModel(service: service)
        await model.send(form())
        XCTAssertEqual(model.state, .editing(problem: .conflict(message: "Ya tienes un reporte abierto de esta categoría en este lugar.")))
        model.edit()
        XCTAssertEqual(model.state, .editing())
        await model.send(form { $0.categoryCode = "ELECTRICAL" })
        XCTAssertEqual(service.createCalls, 2, "another category is another report")
    }

    func testABadFieldGoesUnderItsFieldAndAWaitIsCountedWithTheMonotonicClock() async {
        let service = Service()
        service.createAnswer = .failure(.invalid(field: "place.floorCode", message: "Ese piso no existe."))
        let model = ReportSendModel(service: service)
        await model.send(form())
        XCTAssertEqual(model.state, .editing(issues: [.place: .server("Ese piso no existe.")]))

        var clock: UInt64 = 1_000
        let limited = Service()
        limited.createAnswer = .failure(.throttled(retryAfterSeconds: 3900))
        let waiting = ReportSendModel(service: limited, nanos: { clock })
        await waiting.send(form())
        XCTAssertEqual(waiting.state, .waiting)
        XCTAssertEqual(waiting.waitSeconds, 3900)
        clock += 3_899 * 1_000_000_000
        waiting.tick()
        XCTAssertEqual(waiting.waitSeconds, 1)
        clock += 2_000_000_000
        waiting.tick()
        XCTAssertEqual(waiting.state, .editing())
    }

    func testAConflictAfterALostAnswerReadsFirst() async {
        // Case 1: the lost first send did arrive, so the repeat's 409 is about that very report: it is `sent`.
        let arrived = Service()
        arrived.createAnswer = .failure(.offline)
        arrived.lists = [.success([report("old")]), .success([report("old")]), .success([report("old")]), .success([report("new"), report("old")])]
        let a = ReportSendModel(service: arrived)
        await a.send(form())
        XCTAssertEqual(a.state, .notSent)
        arrived.createAnswer = .failure(.conflict(message: "Ya tienes un reporte abierto de esta categoría en este lugar."))
        await a.send(form())
        XCTAssertEqual(a.state, .sent)

        // Case 2: nothing new on the list, so the 409 is shown as the server said it.
        let refused = Service()
        refused.createAnswer = .failure(.offline)
        refused.lists = [.success([report("old")])]
        let b = ReportSendModel(service: refused)
        await b.send(form())
        refused.createAnswer = .failure(.conflict(message: "Ya tienes 10 reportes abiertos."))
        await b.send(form())
        XCTAssertEqual(b.state, .editing(problem: .conflict(message: "Ya tienes 10 reportes abiertos.")))

        // Case 3: the list cannot be read, so nothing is affirmed: `unsure`, and nothing is offered to repeat.
        let unread = Service()
        unread.createAnswer = .failure(.offline)
        unread.lists = [.success([report("old")]), .success([report("old")]), .success([report("old")]), .failure(.offline)]
        let c = ReportSendModel(service: unread)
        await c.send(form())
        unread.createAnswer = .failure(.conflict(message: "x"))
        await c.send(form())
        XCTAssertEqual(c.state, .unsure)
    }

    func testAConflictWithNoEarlierSendIsShownAtOnce() async {
        let service = Service()
        service.createAnswer = .failure(.conflict(message: "Ya tienes un reporte abierto."))
        let model = ReportSendModel(service: service)
        await model.send(form())
        XCTAssertEqual(model.state, .editing(problem: .conflict(message: "Ya tienes un reporte abierto.")))
        XCTAssertEqual(service.createCalls, 1)
    }
}
