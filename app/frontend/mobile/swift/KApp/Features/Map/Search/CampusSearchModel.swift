import Foundation
import Observation

/// What the search shows under its field.
enum SearchState: Equatable {
    /// Nothing is being looked for: Mapa shows its buildings.
    case idle
    /// One character is typed: not enough to ask with, and said so rather than left blank.
    case tooShort
    case loading
    /// `total` counts every page. A page that failed to arrive leaves what was read and says so in `moreFailed`.
    case results(items: [SearchResult], total: Int, hasMore: Bool, page: Int, loadingMore: Bool, moreFailed: Bool)
    /// A normal answer: the API found nothing for these words.
    case empty
    case offline
    case failed
}

/// Mapa's search, as the person drives it: typing, a shortcut, scrolling to the end. It asks only
/// once typing pauses, only with at least two characters, and an older request is cancelled the
/// moment a newer one starts, so a slow answer can never replace a fresh one.
@Observable
@MainActor
final class CampusSearchModel {
    /// How long typing has to stop before a request is made.
    static let pause: Duration = .milliseconds(350)

    /// What is in the field, exactly as typed.
    private(set) var query = ""
    /// The shortcut that is on, by type code.
    private(set) var type: String?
    private(set) var state: SearchState = .idle
    private(set) var shortcuts: [SearchShortcut] = []
    /// Counts the times something outside the field (the folded bar's "Buscar un salón") asked for it to be focused.
    private(set) var focusRequests = 0

    func askForFocus() { focusRequests += 1 }

    /// Counts the times the search was left for what it found: the field goes back to being a glass.
    private(set) var closeRequests = 0

    func close() {
        clear()
        closeRequests += 1
    }

    private var focusesTaken = 0

    /// Whether a request is still unanswered, once: Mapa may be built after it was asked, and a later visit must not
    /// raise the keyboard again for an old one.
    func takeFocusRequest() -> Bool {
        guard focusesTaken < focusRequests else { return false }
        focusesTaken = focusRequests
        return true
    }

    private let search: CampusSearch
    private let pause: Duration
    private var job: Task<Void, Never>?
    private var loadingShortcuts = false

    init(search: CampusSearch, pause: Duration = CampusSearchModel.pause) {
        self.search = search
        self.pause = pause
    }

    /// What the next request asks with, or nil when there is nothing to ask.
    private var asked: (words: String?, type: String?)? {
        let words = CampusSearch.normalise(query)
        return words == nil && type == nil ? nil : (words, type)
    }

    func onQuery(_ text: String) {
        query = text
        run(wait: true)
    }

    /// Turns the shortcut on, or off when it was on. Turning one on means "show me all of these", so
    /// what was typed is cleared; typing afterwards narrows within the type.
    func toggle(_ typeCode: String) {
        type = type == typeCode ? nil : typeCode
        if type != nil { query = "" }
        run(wait: false)
    }

    func clear() {
        query = ""
        type = nil
        run(wait: false)
    }

    func retry() { run(wait: false) }

    /// Reads the next page, if there is one and it is not being read already.
    func loadMore() {
        guard case .results(let items, _, let hasMore, let page, let loadingMore, _) = state, hasMore, !loadingMore,
              let asked else { return }
        let held = (items: items, total: state.total)
        state = .results(items: items, total: held.total, hasMore: hasMore, page: page, loadingMore: true, moreFailed: false)
        job = Task {
            let outcome = try? await search.search(query: asked.words, type: asked.type, page: page + 1)
            guard !Task.isCancelled else { return }
            if case .found(let more, _, let total, let next)? = outcome {
                // The server breaks ties by `code`, which repeats across buildings, so a result can
                // come in two pages; a list with the same id twice would break the list.
                var seen = Set<String>()
                let joined = (items + more).filter { seen.insert($0.id).inserted }
                state = .results(items: joined, total: total, hasMore: next, page: page + 1, loadingMore: false, moreFailed: false)
            } else {
                state = .results(items: items, total: held.total, hasMore: hasMore, page: page, loadingMore: false, moreFailed: true)
            }
        }
    }

    /// Reads the catalogue of types once, for the shortcuts.
    func loadShortcuts(style: MapStyle = .bundled) async {
        guard shortcuts.isEmpty, !loadingShortcuts else { return }
        loadingShortcuts = true
        defer { loadingShortcuts = false }
        if let types = await search.types() { shortcuts = SearchShortcuts.of(types, style: style) }
    }

    private func run(wait: Bool) {
        job?.cancel()
        guard let asked else {
            state = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .idle : .tooShort
            return
        }
        state = .loading
        job = Task {
            if wait {
                try? await Task.sleep(for: pause)
                guard !Task.isCancelled else { return }
            }
            let outcome: SearchOutcome
            do { outcome = try await search.search(query: asked.words, type: asked.type, page: 0) } catch { return }
            guard !Task.isCancelled else { return }
            switch outcome {
            case .found(let results, _, let total, let hasMore):
                state = results.isEmpty
                    ? .empty
                    : .results(items: results, total: total, hasMore: hasMore, page: 0, loadingMore: false, moreFailed: false)
            case .offline: state = .offline
            case .failed: state = .failed
            }
        }
    }

    /// Waits for what is running, for a test or a screen that must show the answer.
    func settled() async { await job?.value }
}

private extension SearchState {
    var total: Int { if case .results(_, let total, _, _, _, _) = self { total } else { 0 } }
}
