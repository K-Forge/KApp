import Foundation
import Observation

/// "Entregados": what the caller handed in, with where each stands. Empty is only a `200` with nothing in it;
/// a read that failed is said so, and a failed refresh keeps what was shown with a notice that it may be old.
@Observable
@MainActor
final class HandedInModel {
    enum Listing: Equatable {
        case loading
        case loaded(items: [HandedInItem], nextCursor: String?, loadingMore: Bool, moreProblem: LostFoundProblem?, staleProblem: LostFoundProblem?)
        case failed(LostFoundProblem)
    }

    private(set) var listing: Listing = .loading
    private let service: LostFoundService
    private var generation = 0

    init(service: LostFoundService) { self.service = service }

    /// Every time the tab opens, and a retry: the first page again. What was shown stays while it arrives.
    func load() async {
        generation += 1
        let mine = generation
        if case .loaded = listing {} else { listing = .loading }
        do {
            let page = try await service.myHandIns(cursor: nil, limit: RemoteLostFoundService.pageSize)
            guard !Task.isCancelled, mine == generation else { return }
            listing = .loaded(items: page.items, nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil, staleProblem: nil)
        } catch {
            guard !Task.isCancelled, mine == generation else { return }
            let problem = error as? LostFoundProblem ?? .failed
            if case .loaded(let items, let cursor, _, _, _) = listing, !items.isEmpty, problem != .forbidden, problem != .signedOut {
                listing = .loaded(items: items, nextCursor: cursor, loadingMore: false, moreProblem: nil, staleProblem: problem)
            } else {
                listing = .failed(problem)
            }
        }
    }

    func loadMore() async {
        guard case .loaded(let items, let cursor?, false, _, let stale) = listing else { return }
        let mine = generation
        listing = .loaded(items: items, nextCursor: cursor, loadingMore: true, moreProblem: nil, staleProblem: stale)
        do {
            let page = try await service.myHandIns(cursor: cursor, limit: RemoteLostFoundService.pageSize)
            guard !Task.isCancelled, mine == generation else { return }
            let known = Set(items.map(\.id))
            listing = .loaded(items: items + page.items.filter { !known.contains($0.id) }, nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil, staleProblem: stale)
        } catch {
            guard !Task.isCancelled, mine == generation else { return }
            listing = .loaded(items: items, nextCursor: cursor, loadingMore: false, moreProblem: error as? LostFoundProblem ?? .failed, staleProblem: stale)
        }
    }
}
