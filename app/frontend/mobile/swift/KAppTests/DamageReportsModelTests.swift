import XCTest
@testable import KApp

@MainActor
final class DamageReportsModelTests: XCTestCase {
    private final class Service: DamageReportService, @unchecked Sendable {
        var lists: [Result<[DamageReport], DamageReportProblem>] = [.success([])]
        var gate: [CheckedContinuation<Void, Never>] = []
        var holdNextRead = false
        var join: Result<Affected, DamageReportProblem> = .success(Affected(reportId: "a", affectedCount: 4, affectedByMe: true))
        var leave: Result<Affected, DamageReportProblem> = .success(Affected(reportId: "a", affectedCount: 3, affectedByMe: false))
        private(set) var asked: [ReportFilter] = []
        private(set) var joins = 0
        private var reads = 0
        func reports(filter: ReportFilter, cursor: String?, limit: Int) async throws -> DamageReportPage {
            asked.append(filter)
            let index = reads
            reads += 1
            if holdNextRead { holdNextRead = false; await withCheckedContinuation { gate.append($0) } }
            return DamageReportPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: nil)
        }
        func addMyself(reportId: String) async throws -> Affected { joins += 1; return try join.get() }
        func removeMyself(reportId: String) async throws -> Affected { try leave.get() }
        func release() { gate.forEach { $0.resume() }; gate = [] }
        var mineList: [DamageReport] = []
        var withdrawn: DamageReport?
        func myReports(cursor: String?, limit: Int) async throws -> DamageReportPage { DamageReportPage(items: mineList, nextCursor: nil) }
        func withdraw(reportId: String) async throws -> DamageReport { try XCTUnwrap(withdrawn) }
    }

    private struct Map: MapService {
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.badRequest(nil) }
        func buildings() async throws -> [Building] { [Building(code: "EC", name: "Edificio Central", campus: "Main", floors: [BuildingFloor(code: "P2", name: "Piso 2", level: 2)])] }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.badRequest(nil) }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.badRequest(nil) }
        func spaceTypes() async throws -> [SpaceType] { [] }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.badRequest(nil) }
    }

    /// A map whose buildings wait until they are released.
    private final class HeldBuildingsMap: MapService, @unchecked Sendable {
        var gate: [CheckedContinuation<Void, Never>] = []
        func buildings() async throws -> [Building] {
            await withCheckedContinuation { gate.append($0) }
            return [Building(code: "EC", name: "Edificio Central", campus: "Main", floors: [BuildingFloor(code: "P2", name: "Piso 2", level: 2)])]
        }
        func release() { gate.forEach { $0.resume() }; gate = [] }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.badRequest(nil) }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.badRequest(nil) }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.badRequest(nil) }
        func spaceTypes() async throws -> [SpaceType] { [] }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.badRequest(nil) }
    }

    /// A map whose floor plans wait until they are released.
    private final class SlowMap: MapService, @unchecked Sendable {
        var gate: [CheckedContinuation<Void, Never>] = []
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> {
            await withCheckedContinuation { gate.append($0) }
            return .fresh(FloorPlan(code: floor, level: 3, name: "Piso", width: 10, height: 10, spaces: [FloorSpace(code: "S", name: "Baños", typeCode: "OTHER", shape: [])]), etag: nil)
        }
        func release() { gate.forEach { $0.resume() }; gate = [] }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.badRequest(nil) }
        func buildings() async throws -> [Building] { [] }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.badRequest(nil) }
        func spaceTypes() async throws -> [SpaceType] { [] }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.badRequest(nil) }
    }

    private static let place = LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: "P2", floorName: "Piso 2", spaceCode: nil, spaceName: nil)
    private func report(_ id: String, count: Int = 3, joined: Bool = false, mine: Bool = false, status: String = "VALIDATED") -> DamageReport {
        DamageReport(id: id, status: status, categoryCode: "LIGHTING", categoryName: "Iluminación", place: Self.place, reportedOn: "2026-12-23", affectedCount: count, mine: mine, affectedByMe: joined, description: nil, dismissalReason: nil)
    }
    private func model(_ service: Service) -> DamageReportsModel { DamageReportsModel(service: service, map: Map()) }

    func testWithoutABuildingNothingIsAskedAndTheWholeUniversityIsNeverRead() async {
        let service = Service()
        let m = model(service)
        await m.start()
        XCTAssertEqual(m.listing, .needsPlace)
        await m.load()
        await m.choose(building: nil, floor: "P2", space: "A")
        XCTAssertEqual(m.listing, .needsPlace)
        XCTAssertTrue(service.asked.isEmpty)
        await m.choose(building: "EC")
        await m.choose(building: nil)
        XCTAssertEqual(m.listing, .needsPlace)
        XCTAssertTrue(service.asked.allSatisfy { $0.buildingCode != nil })
    }

    func testSeeingTheWholeFloorDropsOnlyTheSpaceAndReadsAgain() async {
        let service = Service()
        let m = model(service)
        await m.choose(building: "EC", floor: "P2", space: "P2-BANOS")
        await m.seeWholeFloor()
        XCTAssertEqual(m.place, ReportFilter(buildingCode: "EC", floorCode: "P2", spaceCode: nil))
        XCTAssertEqual(service.asked.last, ReportFilter(buildingCode: "EC", floorCode: "P2", spaceCode: nil))
        await m.choose(building: "EC", floor: "P2", space: "P2-BANOS")
        XCTAssertEqual(service.asked.count, 3, "going back to the space reads again")
    }

    func testAFailedReadIsNeverEmptyAndAnEmptyReadIsLoadedEmpty() async {
        let failing = Service()
        failing.lists = [.failure(.unavailable)]
        let a = model(failing)
        await a.choose(building: "EC")
        XCTAssertEqual(a.listing, .failed(.unavailable))
        let empty = Service()
        let b = model(empty)
        await b.choose(building: "EC")
        XCTAssertEqual(b.listing, .loaded(items: [], nextCursor: nil, loadingMore: false, moreProblem: nil))
    }

    func testTheAnswerOfAPlaceThatIsNoLongerOnScreenNeverReplacesTheNewOne() async {
        let service = Service()
        service.holdNextRead = true
        service.lists = [.success([report("old-place")]), .success([report("new-place")])]
        let m = model(service)
        let first = Task { await m.choose(building: "EC", floor: "P2") }
        while service.gate.isEmpty { await Task.yield() }
        await m.choose(building: "EC")
        service.release()
        await first.value
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertEqual(items.map(\.id), ["new-place"])
        XCTAssertEqual(m.place.floorCode, nil)
    }

    func testJoiningAdoptsTheCountThatArrivedAndNeverCountsByItself() async {
        let service = Service()
        service.lists = [.success([report("a", count: 3)])]
        let m = model(service)
        await m.choose(building: "EC")
        guard case .loaded(let before, _, _, _) = m.listing else { return XCTFail() }
        await m.toggle(before[0])
        guard case .loaded(let after, _, _, _) = m.listing else { return XCTFail() }
        XCTAssertEqual(after[0].affectedCount, 4)
        XCTAssertTrue(after[0].affectedByMe)
        await m.toggle(after[0])
        guard case .loaded(let left, _, _, _) = m.listing else { return XCTFail() }
        XCTAssertEqual(left[0].affectedCount, 3)
        XCTAssertFalse(left[0].affectedByMe)
    }

    func testAListReadBeforeAJoinDoesNotUndoIt() async {
        let service = Service()
        service.lists = [.success([report("a", count: 3)])]
        let m = model(service)
        // A page is shown, then a refresh starts and is held while the person joins.
        await m.choose(building: "EC")
        service.holdNextRead = true
        let refresh = Task { await m.load() }
        while service.gate.isEmpty { await Task.yield() }
        // The held read still answers the older count: it was asked before the join.
        let item = report("a", count: 3)
        await m.toggle(item)
        service.release()
        await refresh.value
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        XCTAssertEqual(items[0].affectedCount, 4, "the count that arrived last wins over the older list")
        XCTAssertTrue(items[0].affectedByMe)
    }

    func testYourOwnReportAndAClosedOneOfferNothing() async {
        let service = Service()
        service.lists = [.success([report("mine", mine: true), report("done", status: "RESOLVED")])]
        let m = model(service)
        await m.choose(building: "EC")
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        await m.toggle(items[0]); await m.toggle(items[1])
        XCTAssertEqual(service.joins, 0)
    }

    func testARefusalKeepsTheServersSentenceAndReadsThePlaceAgain() async {
        let service = Service()
        service.lists = [.success([report("a")]), .success([])]
        service.join = .failure(.conflict(message: "Este reporte ya está cerrado."))
        let m = model(service)
        await m.choose(building: "EC")
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        await m.toggle(items[0])
        XCTAssertEqual(m.notice, .init(reportId: "a", categoryName: "Iluminación", problem: .conflict(message: "Este reporte ya está cerrado.")))
        XCTAssertEqual(m.listing, .loaded(items: [], nextCursor: nil, loadingMore: false, moreProblem: nil))

        let gone = Service()
        gone.lists = [.success([report("a")]), .success([])]
        gone.join = .failure(.notFound)
        let n = model(gone)
        await n.choose(building: "EC")
        guard case .loaded(let again, _, _, _) = n.listing else { return XCTFail() }
        await n.toggle(again[0])
        XCTAssertEqual(n.notice?.problem, .notFound)
        XCTAssertEqual(gone.asked.count, 2)
    }

    func testTooManyChangesBlockTheButtonsAndSayWhyOnce() async {
        let service = Service()
        service.lists = [.success([report("a"), report("b")])]
        service.join = .failure(.throttled(retryAfterSeconds: 900))
        let m = model(service)
        await m.choose(building: "EC")
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        await m.toggle(items[0])
        XCTAssertTrue(m.changeBlocked)
        await m.toggle(items[1])
        XCTAssertEqual(service.joins, 1, "no second call while blocked")
    }

    func testTheReportsOfTheOldPlaceLeaveAtOnceEvenIfTheMapIsSlow() async {
        let service = Service()
        service.lists = [.success([report("piso-2")]), .success([report("piso-3")])]
        let slow = SlowMap()
        let m = DamageReportsModel(service: service, map: slow)
        await m.choose(building: "EC")
        guard case .loaded(let before, _, _, _) = m.listing else { return XCTFail() }
        XCTAssertEqual(before.map(\.id), ["piso-2"])
        let change = Task { await m.choose(building: "EC", floor: "P3") }
        // The map and the list are read at the same time: reaching the map's gate says nothing about the list. Wait for both, with
        // a limit so a real failure ends the test instead of hanging the suite, and look at the list on every turn: the old
        // place's report must never be on screen, not even before the new one arrives.
        let deadline = Date().addingTimeInterval(10)
        var sawOldList = false
        while Date() < deadline {
            // Once the place is the new floor (set synchronously by `choose`), the old floor's list is wrong on screen.
            if m.place.floorCode == "P3", case .loaded(let items, _, _, _) = m.listing, items.map(\.id) == ["piso-2"] { sawOldList = true }
            if !slow.gate.isEmpty, m.listing != .loading { break }
            await Task.yield()
        }
        XCTAssertFalse(sawOldList, "the old place's reports were on screen")
        XCTAssertFalse(slow.gate.isEmpty, "the map's read never started")
        // The plan of the new floor is still not here: the list is the new place's.
        XCTAssertEqual(m.spaces, .loading)
        guard case .loaded(let during, _, _, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertEqual(during.map(\.id), ["piso-3"])
        slow.release()
        await change.value
        XCTAssertEqual(m.spaceName, nil)
        XCTAssertEqual(m.spaces, .loaded([FloorSpace(code: "S", name: "Baños", typeCode: "OTHER", shape: [])]))
    }

    func testAnOldPlaceStillReadingIsHiddenAtOnceByTheNewChoice() async {
        let service = Service()
        service.lists = [.success([report("old")]), .success([report("new")])]
        let m = model(service)
        await m.choose(building: "EC")
        service.holdNextRead = true
        let change = Task { await m.choose(building: "EC", floor: "P2") }
        while service.gate.isEmpty { await Task.yield() }
        XCTAssertEqual(m.listing, .loading, "the old place's reports are gone while the new one is read")
        service.release()
        await change.value
    }

    func testTheNoticeKeepsTheCategoryOfAReportThatLeftTheList() async {
        let service = Service()
        service.lists = [.success([report("a")]), .success([])]
        service.join = .failure(.notFound)
        let m = model(service)
        await m.choose(building: "EC")
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail() }
        await m.toggle(items[0])
        XCTAssertEqual(m.notice?.categoryName, "Iluminación")
        XCTAssertEqual(m.listing, .loaded(items: [], nextCursor: nil, loadingMore: false, moreProblem: nil))
    }

    func testComingBackToReportReadsThePlaceAgainOnlyAfterAWithdrawalWasApplied() async {
        let service = Service()
        let mineReport = report("a", count: 1, mine: true, status: "REPORTED")
        service.lists = [.success([mineReport]), .success([])]
        service.mineList = [mineReport]
        service.withdrawn = report("a", count: 1, mine: true, status: "WITHDRAWN")
        let m = model(service)
        await m.choose(building: "EC")
        await m.returnToReport()
        XCTAssertEqual(service.asked.count, 1, "nothing changed meanwhile")
        await m.mine.load()
        await m.mine.withdraw(mineReport)
        await m.returnToReport()
        XCTAssertEqual(service.asked.count, 2, "the place's list was read before the withdrawal")
        guard case .loaded(let items, _, _, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertTrue(items.isEmpty)
        await m.returnToReport()
        XCTAssertEqual(service.asked.count, 2, "once is enough")
    }

    func testOpeningOnASpaceChangesThePlaceAtOnceAndNeverShowsThePlaceBefore() async {
        let service = Service()
        service.lists = [.success([report("old-place")]), .success([report("space-report")])]
        let m = model(service)
        await m.choose(building: "EC")
        guard case .loaded(let before, _, _, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertEqual(before.map(\.id), ["old-place"])
        service.holdNextRead = true
        m.open(building: "EC", floor: "P2", space: "P2-BANOS")
        // Nothing awaited: the reading is held, and the screen already is the space's.
        XCTAssertEqual(m.place, ReportFilter(buildingCode: "EC", floorCode: "P2", spaceCode: "P2-BANOS"))
        XCTAssertEqual(m.listing, .loading)
        while service.gate.isEmpty { await Task.yield() }
        let startReading = Task { await m.start() }
        await Task.yield()
        XCTAssertEqual(m.listing, .loading)
        service.release()
        await startReading.value
        guard case .loaded(let after, _, _, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertEqual(after.map(\.id), ["space-report"])
        XCTAssertEqual(service.asked.count, 2, "start() waited for the reading instead of reading the old place or the new one again")
        XCTAssertEqual(service.asked.last?.spaceCode, "P2-BANOS")
    }

    /// The reading `open()` started ends while `start()` still waits for the buildings: `start()` must not read the same
    /// place again. The buildings are held until the reading is over, so the order is the one that used to go wrong.
    func testTheReadingOfOpenThatEndsWhileStartWaitsForTheBuildingsIsNotRepeated() async throws {
        let service = Service()
        service.lists = [.success([report("space-report")])]
        let map = HeldBuildingsMap()
        let m = DamageReportsModel(service: service, map: map)
        m.open(building: "EC", floor: "P2", space: "P2-BANOS")
        let startReading = Task { await m.start() }
        // The buildings are being awaited when the gate holds the first continuation.
        let deadline = Date().addingTimeInterval(10)
        while map.gate.isEmpty, Date() < deadline { try await Task.sleep(for: .milliseconds(2)) }
        XCTAssertFalse(map.gate.isEmpty, "start() is waiting for the buildings")
        // Now the space's reading ends, with the screen's start() still waiting.
        while m.isOpening, Date() < deadline { try await Task.sleep(for: .milliseconds(2)) }
        XCTAssertFalse(m.isOpening, "the reading of open() is over")
        guard case .loaded(let reports, _, _, _) = m.listing else { return XCTFail("\(m.listing)") }
        XCTAssertEqual(reports.map(\.id), ["space-report"])
        map.release()
        await startReading.value
        XCTAssertEqual(service.asked.count, 1, "the place was read once, not again by start()")
    }
}
