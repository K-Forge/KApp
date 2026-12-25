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
    /// The space whose card is open, by `code`.
    private(set) var selected: String?
    /// What the reader chose, nil until they do.
    var preferredMode: MapMode?

    private let service: MapService
    private let repository: FloorRepository
    private var reading: Task<Void, Never>?

    init(service: MapService, repository: FloorRepository? = nil) {
        self.service = service
        self.repository = repository ?? FloorRepository(map: service)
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

    /// Reads the buildings the first time; a screen that already has them keeps them.
    func load() async {
        if case .loaded = buildings { return }
        await reload()
    }

    func reload() async {
        buildings = .loading
        do {
            let all = try await service.buildings()
            buildings = .loaded(all)
            let keep = all.first { $0.code == buildingCode } ?? all.first { $0.startFloor != nil } ?? all.first
            if let keep { await choose(building: keep.code, floor: keep.code == buildingCode ? floorCode : nil) }
        } catch {
            buildings = .failed(error as? APIError ?? .unreadableResponse)
        }
    }

    func choose(building code: String, floor floorCode: String? = nil) async {
        guard case .loaded(let all) = buildings, let building = all.first(where: { $0.code == code }) else { return }
        buildingCode = code
        let wanted = building.floors.first { $0.code == floorCode } ?? building.startFloor
        await choose(floor: wanted?.code)
    }

    /// Reads the floor again: what the retry button does.
    func choose(floor code: String?) async {
        floorCode = code
        selected = nil
        guard let building = buildingCode, let code else {
            reading?.cancel()
            floor = .none
            return
        }
        reading?.cancel()
        floor = .loading
        let task = Task { await self.read(building: building, floor: code) }
        reading = task
        await task.value
    }

    func retryFloor() async { await choose(floor: floorCode) }

    func select(_ space: FloorSpace?) { selected = space?.code }

    private func read(building: String, floor code: String) async {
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
        floor = result
    }
}
