import Foundation
import Observation

/// Mis reclamos: the list, and retiring a claim. Empty is only a `200` with no claims. A retire that is
/// refused, or whose answer was lost, is followed by reading the list again, so the screen shows where the
/// claim really stands before it says anything about it.
@Observable
@MainActor
final class MyClaimsModel {
    enum Listing: Equatable {
        case loading
        case loaded(claims: [MyClaim], nextCursor: String?, loadingMore: Bool, moreProblem: LostFoundProblem?, staleProblem: LostFoundProblem?)
        case failed(LostFoundProblem)
    }

    private(set) var listing: Listing = .loading
    /// Claims being retired: a second tap on one of them does nothing.
    private(set) var retiring: Set<String> = []
    /// Why the last retire did not go through, or nil.
    private(set) var cancelNote: LostFoundProblem?

    private let service: LostFoundService
    private var generation = 0

    init(service: LostFoundService) { self.service = service }

    /// Every time the screen opens, and a retry: the first page again. What was shown stays while it arrives.
    func load() async {
        generation += 1
        let mine = generation
        cancelNote = nil
        if case .loaded = listing {} else { listing = .loading }
        await refresh(mine)
    }

    /// Reads the first page and shows it; a failure keeps what was shown (not an empty list) and says it may be old.
    private func refresh(_ mine: Int) async {
        do {
            let page = try await service.myClaims(cursor: nil, limit: RemoteLostFoundService.pageSize)
            guard !Task.isCancelled, mine == generation else { return }
            listing = .loaded(claims: page.items, nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil, staleProblem: nil)
        } catch {
            guard !Task.isCancelled, mine == generation else { return }
            let problem = error as? LostFoundProblem ?? .failed
            // No claims and a read that failed is not "no claims": it is not knowing. A refusal of the account replaces the list.
            if case .loaded(let claims, let cursor, _, _, _) = listing, !claims.isEmpty, problem != .forbidden, problem != .signedOut {
                listing = .loaded(claims: claims, nextCursor: cursor, loadingMore: false, moreProblem: nil, staleProblem: problem)
            } else {
                listing = .failed(problem)
            }
        }
    }

    func loadMore() async {
        guard case .loaded(let claims, let cursor?, false, _, let stale) = listing else { return }
        let mine = generation
        listing = .loaded(claims: claims, nextCursor: cursor, loadingMore: true, moreProblem: nil, staleProblem: stale)
        do {
            let page = try await service.myClaims(cursor: cursor, limit: RemoteLostFoundService.pageSize)
            guard !Task.isCancelled, mine == generation, case .loaded(let now, _, _, _, let nowStale) = listing else { return }
            // The list as it is now: a retire may have changed a claim while the page was coming.
            let known = Set(now.map(\.id))
            listing = .loaded(claims: now + page.items.filter { !known.contains($0.id) }, nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil, staleProblem: nowStale)
        } catch {
            guard !Task.isCancelled, mine == generation, case .loaded(let now, let next, _, _, let nowStale) = listing else { return }
            listing = .loaded(claims: now, nextCursor: next, loadingMore: false, moreProblem: error as? LostFoundProblem ?? .failed, staleProblem: nowStale)
        }
    }

    func retire(_ claimId: String) async {
        guard !retiring.contains(claimId) else { return }
        retiring.insert(claimId)
        cancelNote = nil
        defer { retiring.remove(claimId) }
        do {
            replace(try await service.cancel(claimId: claimId))
        } catch {
            let problem = error as? LostFoundProblem ?? .failed
            // Whatever the refusal, what the claim is now is what the server says.
            generation += 1
            await refresh(generation)
            var arrived = false
            if problem.outcomeUnknown, case .loaded(let claims, _, _, _, _) = listing {
                arrived = claims.contains { $0.id == claimId && $0.state == .cancelled }
            }
            cancelNote = arrived ? nil : problem
        }
    }

    private func replace(_ updated: MyClaim) {
        guard case .loaded(let claims, let cursor, let more, let moreProblem, let stale) = listing else { return }
        listing = .loaded(claims: claims.map { $0.id == updated.id ? updated : $0 }, nextCursor: cursor, loadingMore: more, moreProblem: moreProblem, staleProblem: stale)
    }

    func dismissNote() { cancelNote = nil }
}
