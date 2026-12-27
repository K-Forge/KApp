import Foundation
import Observation

extension DamageReport {
    /// The same report with the count and mark the server just answered: adopted as they arrive, never computed here.
    func adopting(_ affected: Affected) -> DamageReport {
        DamageReport(id: id, status: status, categoryCode: categoryCode, categoryName: categoryName, place: place, reportedOn: reportedOn,
                     affectedCount: affected.affectedCount, mine: mine, affectedByMe: affected.affectedByMe, description: description, dismissalReason: dismissalReason)
    }
}

/// "Reportar" (#417): the person says where, the app reads the open reports there and offers "Esto también me afecta".
/// Nothing is read or said until there is a building: a list with no building would be the whole university's. A failed
/// read is never "no hay reportes", an answer for a place that is no longer the one on screen never replaces the newer
/// one, and a count adopted from a join is not undone by a list that was read before it.
@Observable
@MainActor
final class DamageReportsModel {
    enum Listing: Equatable {
        /// No building yet: nothing is asked.
        case needsPlace
        case loading
        case loaded(items: [DamageReport], nextCursor: String?, loadingMore: Bool, moreProblem: DamageReportProblem?)
        case failed(DamageReportProblem)
    }

    enum Options<Value: Equatable>: Equatable { case loading, loaded([Value]), failed }
    enum Spaces: Equatable { case none, loading, loaded([FloorSpace]), failed }

    /// What a join or a leave said when it was refused, under the report it was about.
    struct JoinNotice: Equatable {
        let reportId: String
        /// So it can still be said when the report is no longer in the list.
        let categoryName: String
        let problem: DamageReportProblem
    }

    private(set) var listing: Listing = .needsPlace
    private(set) var place = ReportFilter()
    private(set) var buildings: Options<Building> = .loading
    private(set) var categories: Options<DamageCategory> = .loading
    private(set) var spaces: Spaces = .none
    private(set) var staleProblem: DamageReportProblem?
    /// Reports with a join or a leave under way: one change per report at a time.
    private(set) var changing: Set<String> = []
    private(set) var notice: JoinNotice?
    /// Too many changes: joins and leaves wait, and the person is told for how long.
    private(set) var changeBlocked = false

    /// "Mis reportes", beside the place's reports: one screen, two lists.
    let mine: MyReportsModel

    private var withdrawalsSeen = 0

    /// Coming back to "Reportar": the place's list is read again if a withdrawal was applied meanwhile, since it was read before.
    func returnToReport() async {
        guard mine.withdrawals != withdrawalsSeen else { return }
        withdrawalsSeen = mine.withdrawals
        await load()
    }

    private let service: DamageReportService
    private let map: MapService
    private var generation = 0
    private var reading: Task<Void, Never>?
    private var spaceRead: Task<Void, Never>?
    /// Answers of joins and leaves, numbered. A list adopts those that arrived after it was asked.
    private var adopted: [(seq: Int, affected: Affected)] = []
    private var sequence = 0
    private var unblock: Task<Void, Never>?

    init(service: DamageReportService, map: MapService) {
        self.service = service
        self.map = map
        mine = MyReportsModel(service: service)
    }

    var buildingOptions: [Building] { if case .loaded(let all) = buildings { all } else { [] } }
    var selectedBuilding: Building? { buildingOptions.first { $0.code == place.buildingCode } }
    var floorName: String? { selectedBuilding?.floors.first { $0.code == place.floorCode }?.name }
    var spaceName: String? { if case .loaded(let all) = spaces { all.first { $0.code == place.spaceCode }?.name } else { nil } }

    /// Every time the screen opens: the buildings (kept once read) and, if a place was chosen, its reports again.
    func start() async {
        // The reading `open()` started, kept before the first wait: if it ends while the buildings are awaited, `opening`
        // is nil by then, and not having seen it would read the same place a second time.
        let started = opening
        async let kinds: Void = loadCategories()
        if case .loaded = buildings {} else {
            do { buildings = .loaded(try await map.buildings()) } catch { buildings = .failed }
        }
        if let pending = opening ?? started { await pending.value } else if place.buildingCode != nil { await load() }
        await kinds
    }

    func retryBuildings() async {
        buildings = .loading
        await start()
    }

    func loadCategories() async {
        if case .loaded = categories { return }
        categories = .loading
        do { categories = .loaded(try await service.categories()) } catch { categories = .failed }
    }

    var categoryOptions: [DamageCategory] { if case .loaded(let all) = categories { all } else { [] } }

    /// A report form, with its own state: closing it and opening it again starts clean.
    func sendModel() -> ReportSendModel { ReportSendModel(service: service) }

    /// The spaces of one floor as the map draws them, for the form's place. Nil when the map could not be read.
    func spaces(building: String, floor: String) async -> [FloorSpace]? {
        guard case .fresh(let plan, _)? = try? await map.floor(building: building, floor: floor, etag: nil) else { return nil }
        return plan.spaces
    }

    /// The form starts where the person was looking.
    var initialForm: ReportForm { ReportForm(buildingCode: place.buildingCode, floorCode: place.floorCode, spaceCode: place.spaceCode) }

    /// Chooses the place. Without a building nothing is asked and what was on screen goes away; a new place starts again.
    func choose(building: String?, floor: String? = nil, space: String? = nil) async {
        guard let floorChanged = changePlace(building: building, floor: floor, space: space) else { return }
        await readPlace(floorChanged: floorChanged)
    }

    /// Opens the screen on a place at once: the place changes and the list is `.loading` before this returns, and the reading
    /// goes on by itself. The screen's `start()` waits for that reading instead of reading the place again.
    func open(building: String, floor: String?, space: String?) {
        openingToken += 1
        let token = openingToken
        opening?.cancel()
        opening = nil
        guard let floorChanged = changePlace(building: building, floor: floor, space: space) else { return }
        opening = Task {
            await self.readPlace(floorChanged: floorChanged)
            if self.openingToken == token { self.opening = nil }
        }
    }

    /// Whether the reading `open()` started is still going; the tests wait on it instead of guessing with yields.
    var isOpening: Bool { opening != nil }
    private var opening: Task<Void, Never>?
    private var openingToken = 0

    /// The immediate part of choosing: nothing of the old place stays. Nil when the place is the same (or there is none).
    private func changePlace(building: String?, floor: String?, space: String?) -> Bool? {
        let floor = building == nil ? nil : floor
        let space = floor == nil ? nil : space
        let new = ReportFilter(buildingCode: building, floorCode: floor, spaceCode: space)
        guard new != place else { return nil }
        let floorChanged = new.floorCode != place.floorCode || new.buildingCode != place.buildingCode
        place = new
        notice = nil
        staleProblem = nil
        // Whatever was under way is of the old place and must not land here, and its reports must not stay on screen
        // (nor be joined) while the new place is read: the list never waits for the map's floor plan.
        generation += 1
        reading?.cancel()
        guard new.buildingCode != nil else {
            spaceRead?.cancel()
            spaces = .none
            listing = .needsPlace
            return nil
        }
        listing = .loading
        return floorChanged
    }

    private func readPlace(floorChanged: Bool) async {
        async let spacesRead: Void = floorChanged ? loadSpaces() : ()
        await load()
        await spacesRead
    }

    /// "Ver todo el piso": drops the space and keeps the floor.
    func seeWholeFloor() async { await choose(building: place.buildingCode, floor: place.floorCode, space: nil) }

    private func loadSpaces() async {
        spaceRead?.cancel()
        guard let building = place.buildingCode, let floor = place.floorCode else { spaces = .none; return }
        spaces = .loading
        let task = Task {
            let read = try? await self.map.floor(building: building, floor: floor, etag: nil)
            guard !Task.isCancelled, self.place.buildingCode == building, self.place.floorCode == floor else { return }
            if case .fresh(let plan, _)? = read { self.spaces = .loaded(plan.spaces) } else { self.spaces = .failed }
        }
        spaceRead = task
        await task.value
    }

    func retrySpaces() async { await loadSpaces() }

    /// Reads the first page of the chosen place again. With no building it asks nothing.
    func load() async {
        guard place.buildingCode != nil else { listing = .needsPlace; return }
        generation += 1
        let mine = generation
        reading?.cancel()
        if case .loaded = listing {} else { listing = .loading }
        let asked = place
        let startedAt = sequence
        let task = Task { await self.readFirst(asked, mine, startedAt) }
        reading = task
        await task.value
    }

    private func readFirst(_ asked: ReportFilter, _ mine: Int, _ startedAt: Int) async {
        do {
            let page = try await service.reports(filter: asked, cursor: nil, limit: RemoteDamageReportService.pageSize)
            guard !Task.isCancelled, mine == generation else { return }
            listing = .loaded(items: overlay(page.items, since: startedAt), nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil)
            staleProblem = nil
        } catch {
            guard !Task.isCancelled, mine == generation else { return }
            let problem = error as? DamageReportProblem ?? .failed
            if case .loaded(let items, let cursor, _, _) = listing, !items.isEmpty, problem != .forbidden, problem != .signedOut {
                listing = .loaded(items: items, nextCursor: cursor, loadingMore: false, moreProblem: nil)
                staleProblem = problem
            } else {
                listing = .failed(problem)
            }
        }
    }

    func loadMore() async {
        guard case .loaded(let items, let cursor?, false, _) = listing else { return }
        let mine = generation
        let asked = place
        let startedAt = sequence
        listing = .loaded(items: items, nextCursor: cursor, loadingMore: true, moreProblem: nil)
        do {
            let page = try await service.reports(filter: asked, cursor: cursor, limit: RemoteDamageReportService.pageSize)
            guard !Task.isCancelled, mine == generation, case .loaded(let current, _, _, _) = listing else { return }
            let known = Set(current.map(\.id))
            listing = .loaded(items: current + overlay(page.items.filter { !known.contains($0.id) }, since: startedAt), nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil)
        } catch {
            guard !Task.isCancelled, mine == generation, case .loaded(let current, let next, _, _) = listing else { return }
            listing = .loaded(items: current, nextCursor: next, loadingMore: false, moreProblem: error as? DamageReportProblem ?? .failed)
        }
    }

    /// A list adopts the joins and leaves answered after it was asked: what it says about them is older than what the person did.
    private func overlay(_ items: [DamageReport], since: Int) -> [DamageReport] {
        let newer = adopted.filter { $0.seq > since }
        guard !newer.isEmpty else { return items }
        return items.map { item in
            guard let last = newer.last(where: { $0.affected.reportId == item.id }) else { return item }
            return item.adopting(last.affected)
        }
    }

    // MARK: Also affects me

    /// "Esto también me afecta" or "Quitarme". Idempotent on the server: asking twice is the same as once, so a lost answer
    /// is simply asked again. The count and the mark come from the answer, never from here.
    func toggle(_ report: DamageReport) async {
        guard !changing.contains(report.id), !changeBlocked, !report.mine, report.state.isOpen else { return }
        changing.insert(report.id)
        notice = nil
        defer { changing.remove(report.id) }
        do {
            let answer = report.affectedByMe ? try await service.removeMyself(reportId: report.id) : try await service.addMyself(reportId: report.id)
            sequence += 1
            adopted.append((sequence, answer))
            if case .loaded(let items, let cursor, let more, let problem) = listing {
                listing = .loaded(items: items.map { $0.id == answer.reportId ? $0.adopting(answer) : $0 }, nextCursor: cursor, loadingMore: more, moreProblem: problem)
            }
        } catch {
            let problem = error as? DamageReportProblem ?? .failed
            notice = JoinNotice(reportId: report.id, categoryName: report.categoryName, problem: problem)
            switch problem {
            case .throttled(let seconds?) where seconds > 0: block(for: seconds)
            // It is not there any more, or it is closed: what was read is old. Read the place again; the notice stays.
            case .notFound, .conflict: await load()
            default: break
            }
        }
    }

    private func block(for seconds: Int) {
        changeBlocked = true
        unblock?.cancel()
        unblock = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self.changeBlocked = false
        }
    }

    func dismissNotice() { notice = nil }
}
