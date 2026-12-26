import Foundation
import Observation

/// "Buscar" in lost and found (#380): the objects in storage, filtered by category and building and
/// paged by the cursor. A failed read is never an empty list, a new filter starts again, and an answer
/// to a filter that is no longer the one on screen never replaces the newer one.
@Observable
@MainActor
final class LostFoundModel {
    enum Listing: Equatable {
        case loading
        /// `more`: whether another page is behind `nextCursor`; `moreProblem`: that page could not be read, what is shown stays.
        case loaded(items: [PublicItem], nextCursor: String?, loadingMore: Bool, moreProblem: LostFoundProblem?)
        case failed(LostFoundProblem)
    }

    /// The options of a filter: read from the API and the map, never fixed names.
    enum Options<Value: Equatable>: Equatable {
        case loading, loaded([Value]), failed
    }

    private(set) var listing: Listing = .loading
    private(set) var categories: Options<LostCategory> = .loading
    private(set) var buildings: Options<Building> = .loading
    private(set) var filter = ItemFilter()
    /// A refresh of the same filter failed and what is drawn is an older reading. Says so, instead of passing it off as current.
    private(set) var staleProblem: LostFoundProblem?

    /// "Mis reclamos", beside "Buscar": one screen, two lists.
    let claims: MyClaimsModel
    /// "Entregados": what I handed in.
    let handedIn: HandedInModel

    private let service: LostFoundService
    private let map: MapService
    /// Which reading is current: an answer for an older one is dropped.
    private var generation = 0
    private var reading: Task<Void, Never>?

    init(service: LostFoundService, map: MapService) {
        self.service = service
        self.map = map
        claims = MyClaimsModel(service: service)
        handedIn = HandedInModel(service: service)
    }

    /// A hand-in form, with its own state: closing it and opening it again starts clean.
    func handInModel() -> HandInModel { HandInModel(service: service) }

    /// The spaces of one floor as the map draws them, for the hand-in's place. Nil when the map could not be read:
    /// the space is optional, so the form still goes on without it.
    func spaces(building: String, floor: String) async -> [FloorSpace]? {
        guard case .fresh(let plan, _)? = try? await map.floor(building: building, floor: floor, etag: nil) else { return nil }
        return plan.spaces
    }

    /// A claim form for one object, with its own state: closing it and opening it again starts clean.
    func claimModel(for item: PublicItem) -> ClaimModel { ClaimModel(service: service, itemId: item.id) }

    /// Every time the screen opens: the filters' options (kept once read) and the first page, read again.
    /// A list already there stays while the new one arrives; a failure becomes loading again.
    func start() async {
        async let options: Void = loadOptions()
        await load()
        await options
    }

    func loadOptions() async {
        async let kinds: Void = loadCategories()
        async let places: Void = loadBuildings()
        _ = await (kinds, places)
    }

    private func loadCategories() async {
        if case .loaded = categories { return }
        categories = .loading
        do { categories = .loaded(try await service.categories()) } catch { categories = .failed }
    }

    private func loadBuildings() async {
        if case .loaded = buildings { return }
        buildings = .loading
        do { buildings = .loaded(try await map.buildings()) } catch { buildings = .failed }
    }

    /// Changes the filter and starts from the first page: a cursor belongs to one filter.
    func choose(category: String?, building: String?) async {
        let new = ItemFilter(categoryCode: category, buildingCode: building)
        guard new != filter else { return }
        filter = new
        // Another filter is another list: nothing of the old one stays on screen while the new one is read.
        listing = .loading
        staleProblem = nil
        await load()
    }

    func clearFilters() async { await choose(category: nil, building: nil) }

    /// Reads the first page again (a retry, a pull to refresh): what is shown stays until the answer arrives, unless nothing is.
    func load() async {
        generation += 1
        let mine = generation
        reading?.cancel()
        if case .loaded = listing {} else { listing = .loading }
        let asked = filter
        let task = Task { await self.readFirst(asked, mine) }
        reading = task
        await task.value
    }

    private func readFirst(_ asked: ItemFilter, _ mine: Int) async {
        do {
            let page = try await service.items(filter: asked, cursor: nil, limit: RemoteLostFoundService.pageSize)
            // Cancelled or overtaken: the screen already asked for something else.
            guard !Task.isCancelled, mine == generation else { return }
            listing = .loaded(items: page.items, nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil)
            staleProblem = nil
        } catch {
            guard !Task.isCancelled, mine == generation else { return }
            let problem = error as? LostFoundProblem ?? .failed
            // The same filter refreshed and failed: what was read stays, with a notice. A refusal of the account does not.
            // An empty list that could not be confirmed is not shown as "no objects": not knowing is not empty.
            if case .loaded(let items, let cursor, _, _) = listing, !items.isEmpty, problem != .forbidden, problem != .signedOut {
                // A "Ver más" under way was dropped with its generation: the list goes back to waiting for a tap.
                listing = .loaded(items: items, nextCursor: cursor, loadingMore: false, moreProblem: nil)
                staleProblem = problem
            } else {
                listing = .failed(problem)
                staleProblem = nil
            }
        }
    }

    /// "Ver más": the next page, with the cursor as it came. One at a time; the items already shown stay whatever happens.
    func loadMore() async {
        guard case .loaded(let items, let cursor?, false, _) = listing else { return }
        let mine = generation
        let asked = filter
        listing = .loaded(items: items, nextCursor: cursor, loadingMore: true, moreProblem: nil)
        do {
            let page = try await service.items(filter: asked, cursor: cursor, limit: RemoteLostFoundService.pageSize)
            guard !Task.isCancelled, mine == generation else { return }
            // An object listed twice (the list moved while it was read) is drawn once.
            let known = Set(items.map(\.id))
            listing = .loaded(items: items + page.items.filter { !known.contains($0.id) }, nextCursor: page.nextCursor, loadingMore: false, moreProblem: nil)
        } catch {
            guard !Task.isCancelled, mine == generation else { return }
            listing = .loaded(items: items, nextCursor: cursor, loadingMore: false, moreProblem: error as? LostFoundProblem ?? .failed)
        }
    }

    // MARK: Words

    var categoryName: String? {
        guard let code = filter.categoryCode else { return nil }
        if case .loaded(let all) = categories, let found = all.first(where: { $0.code == code }) { return found.name }
        return code
    }

    var buildingName: String? {
        guard let code = filter.buildingCode else { return nil }
        if case .loaded(let all) = buildings, let found = all.first(where: { $0.code == code }) { return found.name }
        return code
    }

    /// The options as plain lists, for a form: empty until they are read.
    var categoryOptions: [LostCategory] { if case .loaded(let all) = categories { all } else { [] } }
    var buildingOptions: [Building] { if case .loaded(let all) = buildings { all } else { [] } }

    /// What an empty answer says, by what was asked: four wordings, as Android's.
    var emptyTitle: String {
        switch (categoryName, buildingName) {
        case (nil, nil): "No hay objetos por reclamar"
        case (let category?, nil): "No hay objetos de «\(category)» por reclamar"
        case (nil, let building?): "No hay objetos por reclamar encontrados en \(building)"
        case (let category?, let building?): "No hay objetos de «\(category)» por reclamar encontrados en \(building)"
        }
    }
}

enum LostFoundText {
    private static let months = ["ene.", "feb.", "mar.", "abr.", "may.", "jun.", "jul.", "ago.", "sep.", "oct.", "nov.", "dic."]

    /// The day it was found, short and in Spanish: "22 de dic.". A date this build cannot read is shown as it was sent.
    static func foundOn(_ text: String) -> String {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return text }
        return "\(parts[2]) de \(months[parts[1] - 1])"
    }
}
