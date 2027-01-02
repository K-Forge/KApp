import Foundation
import Observation

/// How Mapa shows a floor: the drawing, or the Lista that VoiceOver and large text can read.
enum MapMode: String, CaseIterable, Identifiable {
    case canvas, list

    var id: Self { self }
    var title: String { self == .canvas ? "Plano" : "Lista" }

    /// The reader's own choice once they made one; else the Lista with VoiceOver or text at an
    /// accessibility size, the plano otherwise. A floor with nothing drawn on it is only the Lista.
    static func effective(preferred: MapMode?, accessibilitySize: Bool, voiceOver: Bool, drawn: Bool) -> MapMode {
        guard drawn else { return .list }
        return preferred ?? (accessibilitySize || voiceOver ? .list : .canvas)
    }
}

/// A space to open on Mapa, by where the map keeps it: its building, its floor and its code, which is
/// only unique inside a building. A search result and a class's room open Mapa the same way, through this.
struct SpaceTarget: Equatable {
    let buildingCode: String
    let floorCode: String
    let code: String
}

/// What Mapa knows: the buildings, the one chosen and its floor. It says only what it read: a floor
/// not read yet is loading or failed, never empty, and a `404` is not a network failure.
@Observable
@MainActor
final class MapModel {
    enum Buildings: Equatable {
        case loading
        case loaded([Building])
        case failed(APIError)
    }

    enum Floor: Equatable {
        /// No floor to read: nothing is chosen, or the building has no floors.
        case none
        case loading
        case loaded(FloorReading)
        /// The server has no such floor (`404`): not a connection problem, retrying will not help.
        case notFound
        case failed(APIError)
    }

    private(set) var buildings: Buildings = .loading
    private(set) var buildingCode: String?
    private(set) var floorCode: String?
    private(set) var floor: Floor = .none
    /// The floor on screen is being read again: it stays in view meanwhile.
    private(set) var refreshing = false
    /// The buildings could not be updated: the ones already read are still shown, and it says so.
    private(set) var buildingsStale = false
    /// The space whose card is open, by `code`.
    private(set) var selected: String?
    /// The space the plano opens centred on, when a search sent the reader to it.
    private(set) var focus: String?
    /// What the reader chose, nil until they do.
    var preferredMode: MapMode?
    /// A space that is not drawn was opened from a search: the Lista shows it, for this opening only.
    /// It ends with the reader's next choice of floor or of view, and never replaces what they chose.
    private(set) var openInList = false
    /// Why a search result could not be opened, said as it is. Nil when there is nothing to say.
    private(set) var openNotice: String?
    /// The result being opened: its space is selected once its own floor has been read.
    private var wanted: SpaceTarget?

    /// The view the reader chose, or the Lista for a space that is not drawn.
    var chosenMode: MapMode? { openInList ? .list : preferredMode }

    func setMode(_ mode: MapMode) {
        preferredMode = mode
        openInList = false
    }

    /// The whole campus instead of a floor: what Mapa opens on. Going to a place turns it off.
    var showsCampus = true
    /// The campus has already made its opening in this session.
    var campusOpened = false
    /// The floors read in this session, so the ride between floors draws the ones already seen.
    private(set) var seen: [String: FloorPlan] = [:]

    /// Mapa's search over the whole campus.
    let search: CampusSearchModel

    private let service: MapService
    private let repository: FloorRepository
    private var reading: Task<Void, Never>?

    init(service: MapService, repository: FloorRepository? = nil) {
        self.service = service
        self.repository = repository ?? FloorRepository(map: service)
        search = CampusSearchModel(search: CampusSearch(map: service))
    }

    var building: Building? {
        guard case .loaded(let all) = buildings else { return nil }
        return all.first { $0.code == buildingCode }
    }

    /// The chosen building's floors, the lowest first.
    var floors: [BuildingFloor] { (building?.floors ?? []).sorted { $0.level < $1.level } }

    /// The chosen space, when the floor read has it.
    var space: FloorSpace? {
        guard case .loaded(let reading) = floor, let selected else { return nil }
        return reading.plan.spaces.first { $0.code == selected }
    }

    /// The first reading of the buildings, shared: whoever arrives while it is under way waits for it.
    private var firstReading: Task<Void, Never>?
    /// Where the reader asked to go before the buildings were known: opened the moment they are, and
    /// dropped if they choose a building or floor of their own first.
    private var pending: SpaceTarget?
    /// The destination being opened came from a class: its card opens with the steps already asked.
    private var wantsDirections = false
    /// The card of the space on screen shows the steps unfolded (it came from a class, not from a tap).
    private(set) var directionsOpen = false
    /// One model per space opened: a floor read again or a redraw keeps the steps; another space starts over.
    @ObservationIgnored private var directionsModel: (target: SpaceTarget, model: DirectionsModel)?

    /// Reads the buildings the first time; a screen that already has them keeps them. One reading at
    /// a time: a second caller waits for the first instead of starting its own.
    func load() async {
        if case .loaded = buildings { return }
        if let firstReading { return await firstReading.value }
        let task = Task { await self.reload() }
        firstReading = task
        await task.value
        if firstReading == task { firstReading = nil }
    }

    /// What the screen does each time the tab shows: the first time it reads the buildings; later it
    /// reads the floor again, so a saved copy does not stay until the reader changes floor.
    func appeared() async {
        if case .loaded = buildings { await refresh() } else { await load() }
    }

    /// Reads the floor on screen again without taking the drawing off it. A failure leaves what was
    /// shown (a saved copy keeps its date); only a `404` changes it, because then the floor is gone.
    func refresh() async {
        guard case .loaded = floor, let building = buildingCode, let code = floorCode else { return }
        reading?.cancel()
        refreshing = true
        let task = Task { await self.read(building: building, floor: code, keepingOnFailure: true) }
        reading = task
        await task.value
        if reading == task { refreshing = false }
    }

    func reload() async {
        // Buildings already read stay on screen while they are read again, and when that fails.
        let held: Bool
        if case .loaded = buildings { held = true } else { held = false; buildings = .loading }
        do {
            let all = try await service.buildings()
            buildings = .loaded(all)
            buildingsStale = false
            // Somewhere was asked for before the buildings were known: go straight to its floor.
            if let target = pending {
                pending = nil
                await openKnown(target)
                return
            }
            let keep = all.first { $0.code == buildingCode } ?? all.first { $0.startFloor != nil } ?? all.first
            if let keep { await choose(building: keep.code, floor: keep.code == buildingCode ? floorCode : nil) }
        } catch {
            if held { buildingsStale = true } else { buildings = .failed(error as? APIError ?? .unreadableResponse) }
        }
    }

    /// Reads the other floors of the building on screen, so the ride between them draws them. A floor that cannot be
    /// read is left for when it is chosen.
    func preload() async {
        guard let building = buildingCode else { return }
        for floor in floors where seen["\(building)/\(floor.code)"] == nil {
            let reading = try? await repository.floor(building: building, floor: floor.code)
            guard !Task.isCancelled, buildingCode == building else { return }
            if let reading { seen["\(building)/\(floor.code)"] = reading.plan }
        }
    }

    func choose(building code: String, floor floorCode: String? = nil) async {
        pending = nil
        guard case .loaded(let all) = buildings, let building = all.first(where: { $0.code == code }) else { return }
        buildingCode = code
        let wanted = building.floors.first { $0.code == floorCode } ?? building.startFloor
        await choose(floor: wanted?.code)
    }

    /// Reads the floor again: what the retry button does.
    func choose(floor code: String?) async { await choose(floor: code, opening: nil) }

    private func choose(floor code: String?, opening result: SpaceTarget?) async {
        if result == nil { pending = nil; wantsDirections = false }
        floorCode = code
        selected = nil
        focus = nil
        wanted = result
        openInList = false
        openNotice = nil
        guard let building = buildingCode, let code else {
            reading?.cancel()
            floor = .none
            return
        }
        reading?.cancel()
        refreshing = false
        floor = .loading
        let task = Task { await self.read(building: building, floor: code, keepingOnFailure: false) }
        reading = task
        await task.value
    }

    /// Opens a search result: its building and floor, with the space selected and, when the plan
    /// draws it, centred. Codes are only unique inside a building, so nothing is selected unless the
    /// floor read is the result's own building and floor and has the space; otherwise it says so.
    /// One the plan does not draw opens in the Lista, whose card says so.
    func open(_ result: SearchResult) async { await open(result.target) }

    /// `withDirections`: the reader already asked for the way (from a class), so the card opens unfolded.
    func open(_ result: SpaceTarget, withDirections: Bool = false) async {
        wantsDirections = withDirections
        showsCampus = false
        if case .loaded = buildings { return await openKnown(result) }
        // The buildings are not known yet, or could not be read: the destination waits for them. A
        // failed reading is shown as a failure, never as a place that is gone, and Reintentar opens it.
        pending = result
        openNotice = nil
        if case .failed = buildings { await reload() } else { await load() }
    }

    private func openKnown(_ result: SpaceTarget) async {
        guard case .loaded(let all) = buildings,
              let building = all.first(where: { $0.code == result.buildingCode }),
              building.floors.contains(where: { $0.code == result.floorCode })
        else {
            openNotice = Self.gone
            return
        }
        buildingCode = result.buildingCode
        await choose(floor: result.floorCode, opening: result)
    }

    /// Selects the space being opened once its floor is on screen.
    private func settleOpening() {
        guard let result = wanted, buildingCode == result.buildingCode, floorCode == result.floorCode,
              case .loaded(let reading) = floor else { return }
        wanted = nil
        guard let space = reading.plan.spaces.first(where: { $0.code == result.code }) else {
            openNotice = Self.gone
            return
        }
        selected = space.code
        directionsOpen = wantsDirections
        directionsModel = nil
        wantsDirections = false
        let drawn = space.shape.count >= 3
        focus = drawn ? space.code : nil
        openInList = !drawn
    }

    static let gone = "Ese lugar ya no está en el mapa."

    /// The steps to a space of the floor on screen, asked of the map by its own building and code.
    func directions(for space: FloorSpace) -> DirectionsModel? {
        guard let buildingCode, let floorCode else { return nil }
        let target = SpaceTarget(buildingCode: buildingCode, floorCode: floorCode, code: space.code)
        if let held = directionsModel, held.target == target { return held.model }
        let model = DirectionsModel(map: service, target: target, wings: building?.wings ?? [])
        if directionsOpen { model.show() }
        directionsModel = (target, model)
        return model
    }

    func retryFloor() async { await choose(floor: floorCode, opening: wanted) }

    func select(_ space: FloorSpace?) {
        // Every new opening starts by where it came from: a stored model never carries over.
        directionsOpen = false
        directionsModel = nil
        selected = space?.code
    }

    private func read(building: String, floor code: String, keepingOnFailure: Bool) async {
        let result: Floor
        do {
            result = .loaded(try await repository.floor(building: building, floor: code))
        } catch APIError.notFound {
            result = .notFound
        } catch {
            result = .failed(error as? APIError ?? .unreadableResponse)
        }
        // A slower answer for a floor the reader already left does not replace the one they chose.
        guard !Task.isCancelled, buildingCode == building, floorCode == code else { return }
        if keepingOnFailure, case .failed = result { return }
        floor = result
        if case .loaded(let reading) = result { seen["\(building)/\(code)"] = reading.plan }
        settleOpening()
    }
}
