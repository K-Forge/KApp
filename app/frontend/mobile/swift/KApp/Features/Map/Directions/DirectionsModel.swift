import Foundation
import Observation

/// The steps to one room: asked when the section opens and again on a retry or when "Sin escaleras"
/// changes. Each way the read can end is its own state; none is drawn as an empty list, and a
/// `404` is the map not having the room, which a connection failure is not.
@Observable
@MainActor
final class DirectionsModel {
    enum State: Equatable {
        case loading
        case found(Directions)
        /// `404`: the map has no such space or building.
        case notOnMap
        case offline
        case failed
    }

    private(set) var state: State = .loading
    /// The "Sin escaleras" switch.
    private(set) var stepFree = false
    /// The section is unfolded: the reader asked for the way. Kept here so a redraw does not fold it.
    private(set) var isOpen = false

    private let map: MapService
    private let target: SpaceTarget
    /// The wings the destination's building declares, to say a wing by its name.
    private let wings: [BuildingWing]
    private var job: Task<Void, Never>?

    init(map: MapService, target: SpaceTarget, wings: [BuildingWing] = []) {
        self.map = map
        self.target = target
        self.wings = wings
    }

    /// The destination's wing as the building calls it ("Ala central"), nil when the building does
    /// not name it: then only the code is known and is said as it is.
    func wingName(of directions: Directions) -> String? {
        guard let code = directions.destination.wing else { return nil }
        let name = wings.first { $0.code == code }?.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name?.isEmpty == false ? name : nil
    }

    /// Unfolds the section and asks, once: a second call while it is open changes nothing.
    func show() {
        guard !isOpen else { return }
        isOpen = true
        Task { await load() }
    }

    func load() async {
        job?.cancel()
        state = .loading
        let task = Task { await self.read() }
        job = task
        await task.value
    }

    func setStepFree(_ on: Bool) async {
        stepFree = on
        await load()
    }

    private func read() async {
        let answer: State
        do {
            answer = .found(try await map.directions(to: target.code, building: target.buildingCode, stepFree: stepFree))
        } catch APIError.notFound {
            answer = .notOnMap
        } catch APIError.offline {
            answer = .offline
        } catch {
            if (error is CancellationError) || (error as? URLError)?.code == .cancelled { return }
            answer = .failed
        }
        // A slower answer for what was asked before (the switch flipped meanwhile) never replaces the newer.
        guard !Task.isCancelled else { return }
        state = answer
    }
}
