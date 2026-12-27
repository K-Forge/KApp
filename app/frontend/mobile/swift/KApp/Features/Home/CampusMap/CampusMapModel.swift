import Observation

/// The campus Inicio draws behind its band, read once. Inicio never waits for it and never says it failed: without
/// it the screen is as it is without a map.
@MainActor
@Observable
final class CampusMapModel {
    private(set) var geometry: CampusMapGeometry?
    @ObservationIgnored private let service: MapService
    @ObservationIgnored private var reading = false

    init(service: MapService) {
        self.service = service
    }

    /// Reads the buildings and the ground of their campus, unless they are already here or on their way. After a
    /// failure, the next call tries again.
    func load() async {
        guard geometry == nil, !reading else { return }
        reading = true
        defer { reading = false }
        guard let buildings = try? await service.buildings(),
              let campus = buildings.first(where: { !$0.footprint.isEmpty })?.campus,
              let ground = try? await service.ground(campus: campus)
        else { return }
        geometry = CampusMapGeometry(ground: ground, buildings: buildings)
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
