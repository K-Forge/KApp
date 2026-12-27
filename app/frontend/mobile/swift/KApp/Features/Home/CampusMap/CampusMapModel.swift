import Observation

/// The campus Inicio draws behind its band. Inicio never waits for it and never says it failed: without it the screen
/// is as it is without a map.
@MainActor
@Observable
final class CampusMapModel {
    private(set) var geometry: CampusMapGeometry?
    @ObservationIgnored private let service: MapService
    @ObservationIgnored private let store: CampusMapStore
    @ObservationIgnored private var reading = false
    /// The server has answered about the ground: nothing more to ask in this session.
    @ObservationIgnored private var answered = false

    init(service: MapService, store: CampusMapStore = .standard) {
        self.service = service
        self.store = store
    }

    /// Draws with the kept ground, then asks the server whether it still stands. Without an answer the copy stays, and
    /// the next call asks again. `404` is no map: nothing is drawn and nothing is kept.
    func load() async {
        guard !answered, !reading else { return }
        reading = true
        defer { reading = false }
        guard let buildings = try? await service.buildings(),
              let campus = buildings.first(where: { !$0.footprint.isEmpty })?.campus
        else { return }
        let saved = store.read()
        let kept = saved?.ground.campus == campus ? saved : nil
        if geometry == nil, let kept { geometry = CampusMapGeometry(ground: kept.ground, buildings: buildings) }
        do {
            switch try await service.ground(campus: campus, etag: kept?.etag) {
            case .fresh(let ground, let etag):
                geometry = CampusMapGeometry(ground: ground, buildings: buildings)
                store.write(.init(ground: ground, etag: etag))
                answered = true
            case .notModified:
                answered = kept != nil
            }
        } catch APIError.notFound {
            answered = true
            geometry = nil
            store.delete()
        } catch {
            // Offline or a bad answer: what is drawn stays.
        }
    }
}

extension CampusMapFocus {
    /// What the map shows for what is happening: in class, its building; before leaving, also the building the
    /// person comes from; otherwise the whole campus.
    static func make(_ state: NowState, today classes: [ClassOccurrence]) -> CampusMapFocus {
        switch state {
        case .inClass(let lesson, _, _, _, _):
            return CampusMapFocus(target: lesson.buildingCode, color: lesson.color)
        case .startingSoon(let lesson, _, _, _, _, _):
            let origin = Leave.previousInOtherBuilding(classes, lesson)?.buildingCode
            return CampusMapFocus(target: lesson.buildingCode, origin: origin, color: lesson.color)
        case .inEvent, .free, .doneForToday, .noClassesToday, .unknown:
            return CampusMapFocus()
        }
    }
}
