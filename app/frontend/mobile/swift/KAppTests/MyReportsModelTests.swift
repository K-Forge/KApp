import XCTest
@testable import KApp

@MainActor
final class MyReportsModelTests: XCTestCase {
    private final class Service: DamageReportService, @unchecked Sendable {
        var lists: [Result<[DamageReport], DamageReportProblem>] = [.success([])]
        var withdrawAnswer: Result<DamageReport, DamageReportProblem> = .failure(.offline)
        private(set) var withdrawCalls = 0
        private var reads = 0
        var gate: [CheckedContinuation<Void, Never>] = []
        var holdNextRead = false
        /// The first page says there is more.
        var hasMore = false
        func myReports(cursor: String?, limit: Int) async throws -> DamageReportPage {
            let index = reads
            reads += 1
            let hold = holdNextRead
            holdNextRead = false
            if hold { await withCheckedContinuation { gate.append($0) } }
            return DamageReportPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: hasMore && cursor == nil ? "c" : nil)
        }
        func release() { gate.forEach { $0.resume() }; gate = [] }
        func withdraw(reportId: String) async throws -> DamageReport { withdrawCalls += 1; return try withdrawAnswer.get() }
    }

    private static let place = LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: "P2", floorName: "Piso 2", spaceCode: nil, spaceName: nil)
    private func report(_ id: String, status: String = "REPORTED", count: Int = 1, mine: Bool = true) -> DamageReport {
        DamageReport(id: id, status: status, categoryCode: "LIGHTING", categoryName: "Iluminación", place: Self.place, reportedOn: "2026-12-23", affectedCount: count, mine: mine, affectedByMe: true, description: "Lámparas apagadas", dismissalReason: nil)
    }

    func testOnlyAnAuthorsSentReportNobodyElseJoinedCanBeWithdrawn() {
        XCTAssertTrue(MyReportsModel.canWithdraw(report("a")))
        XCTAssertFalse(MyReportsModel.canWithdraw(report("a", count: 2)))
        XCTAssertFalse(MyReportsModel.canWithdraw(report("a", status: "VALIDATED")))
        XCTAssertFalse(MyReportsModel.canWithdraw(report("a", status: "WITHDRAWN")))
        XCTAssertFalse(MyReportsModel.canWithdraw(report("a", mine: false)))
    }

    func testAFailedReadIsNeverAnEmptyListAndAnEmptyReadIsEmpty() async {
        let failing = Service()
        failing.lists = [.failure(.unavailable)]
        let a = MyReportsModel(service: failing)
        await a.load()
        XCTAssertEqual(a.listing, .failed(.unavailable))
        let empty = Service()
        let b = MyReportsModel(service: empty)
        await b.load()
        XCTAssertEqual(b.listing, .loaded(items: [], nextCursor: nil, loadingMore: false, moreProblem: nil))
    }

    func testAWithdrawalIsAdoptedFromTheAnswerAndNotRepeated() async {
        let service = Service()
        service.lists = [.success([report("a")])]
        service.withdrawAnswer = .success(report("a", status: "WITHDRAWN"))
        let m = MyReportsModel(service: service)
        await m.load()
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        await m.withdraw(items[0])
        guard case .loaded(let after, _, _, _) = m.listing else { return XCTFail() }
        XCTAssertEqual(after[0].state, .withdrawn)
        XCTAssertEqual(service.withdrawCalls, 1)
        await m.withdraw(after[0])
        XCTAssertEqual(service.withdrawCalls, 1, "a withdrawn report offers nothing")
    }

    func testALostAnswerIsConfirmedByReadingAndNeverAssumed() async {
        // It was applied: the list shows it withdrawn, with no note.
        let applied = Service()
        applied.lists = [.success([report("a")]), .success([report("a", status: "WITHDRAWN")])]
        let a = MyReportsModel(service: applied)
        await a.load()
        guard case .loaded(let items, _, _, _) = a.listing else { return XCTFail() }
        await a.withdraw(items[0])
        XCTAssertNil(a.note)
        guard case .loaded(let after, _, _, _) = a.listing else { return XCTFail() }
        XCTAssertEqual(after[0].state, .withdrawn)
        XCTAssertEqual(a.withdrawals, 1, "seen withdrawn after a lost answer counts as applied, so the place's list is read again")

        // It was not: the list still shows it, and the note says so.
        let missed = Service()
        missed.lists = [.success([report("a")]), .success([report("a")])]
        let b = MyReportsModel(service: missed)
        await b.load()
        await b.withdraw(items[0])
        XCTAssertEqual(b.note?.kind, .notWithdrawn)
        XCTAssertEqual(b.withdrawals, 0)

        // The list cannot be read: nothing is affirmed.
        let unread = Service()
        unread.lists = [.success([report("a")]), .failure(.offline)]
        let c = MyReportsModel(service: unread)
        await c.load()
        await c.withdraw(items[0])
        XCTAssertEqual(c.note?.kind, .unknown)
        XCTAssertEqual(unread.withdrawCalls, 1)
    }

    func testARefusalSaysWhatTheServerSaidAndReadsAgain() async {
        let service = Service()
        service.lists = [.success([report("a")]), .success([report("a", count: 2)])]
        service.withdrawAnswer = .failure(.conflict(message: "Otra persona ya se sumó a este reporte."))
        let m = MyReportsModel(service: service)
        await m.load()
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        await m.withdraw(items[0])
        XCTAssertEqual(m.note?.kind, .refused(.conflict(message: "Otra persona ya se sumó a este reporte.")))
        guard case .loaded(let after, _, _, _) = m.listing else { return XCTFail() }
        XCTAssertEqual(after[0].affectedCount, 2)
        XCTAssertFalse(MyReportsModel.canWithdraw(after[0]))
    }

    func testARefreshThatWasOnItsWayWhenTheWithdrawalLandedNeverBringsBackTheOldState() async {
        let service = Service()
        service.lists = [.success([report("a")]), .success([report("a")]), .success([report("a", status: "WITHDRAWN")])]
        service.withdrawAnswer = .success(report("a", status: "WITHDRAWN"))
        let m = MyReportsModel(service: service)
        await m.load()
        service.holdNextRead = true
        let refresh = Task { await m.load() }
        while service.gate.isEmpty { await Task.yield() }
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        await m.withdraw(items[0])
        service.release()
        await refresh.value
        guard case .loaded(let after, _, _, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertEqual(after.map(\.state), [.withdrawn])
    }

    func testARefreshTheUserAskedForThatEndsWellRemovesTheNoteButTheOwnReadAfterARefusalKeepsIt() async {
        let service = Service()
        service.lists = [.success([report("a")]), .failure(.offline), .success([report("a", status: "WITHDRAWN")])]
        let m = MyReportsModel(service: service)
        await m.load()
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        await m.withdraw(items[0])
        XCTAssertEqual(m.note?.kind, .unknown)
        await m.load()
        guard case .loaded(let after, _, _, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertEqual(after.map(\.state), [.withdrawn])
        XCTAssertNil(m.note, "the person asked for it and it ended well")

        let refused = Service()
        refused.lists = [.success([report("a")]), .success([report("a", count: 2)])]
        refused.withdrawAnswer = .failure(.conflict(message: "Alguien se sumó."))
        let n = MyReportsModel(service: refused)
        await n.load()
        guard case .loaded(let again, _, _, _) = n.listing else { return XCTFail() }
        await n.withdraw(again[0])
        XCTAssertEqual(n.note?.kind, .refused(.conflict(message: "Alguien se sumó.")), "the model's own read keeps it")
    }

    func testAMoreReadThatWasWaitingWhenTheConfirmationCouldNotBeReadIsNotLeftLoadingForever() async {
        let service = Service()
        service.hasMore = true
        service.lists = [.success([report("a")]), .success([report("b")]), .failure(.offline)]
        let m = MyReportsModel(service: service)
        await m.load()
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        service.holdNextRead = true
        let more = Task { await m.loadMore() }
        while service.gate.isEmpty { await Task.yield() }
        await m.withdraw(items[0])
        XCTAssertEqual(m.note?.kind, .unknown)
        service.release()
        await more.value
        guard case .loaded(_, _, let loading, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertFalse(loading)
    }
}
