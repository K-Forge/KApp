import Foundation
import Observation

/// "Mis reportes" (#417): the caller's own reports in any state, and withdrawing one. A failed read is never "aún no has
/// reportado nada", and a withdrawal whose answer was lost is confirmed by reading the list again, never taken for done.
@Observable
@MainActor
final class MyReportsModel {
    enum Listing: Equatable {
        case loading
        case loaded(items: [DamageReport], nextCursor: String?, loadingMore: Bool, moreProblem: DamageReportProblem?)
        case failed(DamageReportProblem)
    }

    /// What a withdrawal that did not end in "withdrawn" says, under the list.
    struct Note: Equatable {
        enum Kind: Equatable {
            /// The answer was lost and the list could not say what happened.
            case unknown
            /// The list was read and the report is still there, not withdrawn.
            case notWithdrawn
            case refused(DamageReportProblem)
        }
        let reportId: String
        let categoryName: String
        let kind: Kind
    }

    private(set) var listing: Listing = .loading
    private(set) var staleProblem: DamageReportProblem?
    private(set) var withdrawing: Set<String> = []
    private(set) var note: Note?

    private let service: DamageReportService
    private var generation = 0
    private var reading: Task<Void, Never>?

    init(service: DamageReportService) { self.service = service }

    /// The contract lets only the author withdraw, only while it is `REPORTED` and nobody else is on it.
    static func canWithdraw(_ report: DamageReport) -> Bool { report.mine && report.state == .reported && report.affectedCount <= 1 }

    /// Reads the first page again. What is shown stays until the answer arrives, unless nothing is.
    func load() async {
        generation += 1
        let mine = generation
        reading?.cancel()
        if case .loaded = listing {} else { listing = .loading }
        let task = Task { await self.readFirst(mine) }
        reading = task
        await task.value
    }

    private func readFirst(_ mine: Int) async {
        do {
            let page = try await service.myReports(cursor: nil, limit: RemoteDamageReportService.pageSize)
            guard !Task.isCancelled, mine == generation else { return }
            apply(page)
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

    private func apply(_ page: DamageReportPage) {
        listing = .loaded(items: page.items, nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil)
        staleProblem = nil
    }

    func loadMore() async {
        guard case .loaded(let items, let cursor?, false, _) = listing else { return }
        let mine = generation
        listing = .loaded(items: items, nextCursor: cursor, loadingMore: true, moreProblem: nil)
        do {
            let page = try await service.myReports(cursor: cursor, limit: RemoteDamageReportService.pageSize)
            guard !Task.isCancelled, mine == generation, case .loaded(let current, _, _, _) = listing else { return }
            let known = Set(current.map(\.id))
            listing = .loaded(items: current + page.items.filter { !known.contains($0.id) }, nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil)
        } catch {
            guard !Task.isCancelled, mine == generation, case .loaded(let current, let next, _, _) = listing else { return }
            listing = .loaded(items: current, nextCursor: next, loadingMore: false, moreProblem: error as? DamageReportProblem ?? .failed)
        }
    }

    /// Withdraws one report, once. A `409` or a `404` says what the server said and reads the list again; an answer that never
    /// came is confirmed by reading the list: only a report seen as withdrawn is said to be withdrawn.
    func withdraw(_ report: DamageReport) async {
        guard Self.canWithdraw(report), !withdrawing.contains(report.id) else { return }
        withdrawing.insert(report.id)
        note = nil
        defer { withdrawing.remove(report.id) }
        do {
            let updated = try await service.withdraw(reportId: report.id)
            if case .loaded(let items, let cursor, let more, let problem) = listing {
                listing = .loaded(items: items.map { $0.id == updated.id ? updated : $0 }, nextCursor: cursor, loadingMore: more, moreProblem: problem)
            }
        } catch {
            let problem = error as? DamageReportProblem ?? .failed
            if problem.outcomeUnknown {
                await confirm(report)
            } else {
                note = Note(reportId: report.id, categoryName: report.categoryName, kind: .refused(problem))
                if problem == .notFound || { if case .conflict = problem { true } else { false } }() { await load() }
            }
        }
    }

    private func confirm(_ report: DamageReport) async {
        generation += 1
        reading?.cancel()
        let page = try? await service.myReports(cursor: nil, limit: RemoteDamageReportService.pageSize)
        guard let page, let seen = page.items.first(where: { $0.id == report.id }) else {
            // Not read, or not on the first page: nothing is affirmed.
            note = Note(reportId: report.id, categoryName: report.categoryName, kind: .unknown)
            return
        }
        apply(page)
        if seen.state != .withdrawn { note = Note(reportId: report.id, categoryName: report.categoryName, kind: .notWithdrawn) }
    }
}
