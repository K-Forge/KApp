import Foundation

/// How a class's room is said (#468, row 5). SINU gives a code; when the code is not a door number
/// ("P2-A"), the map may know the room by a name people use, and then the name is said instead.
enum RoomText {

    /// A door number ("405") is said as it is. A code with a dash ("P2-A") is SINU's own and the map
    /// may name it.
    static func isRoomCode(_ room: String) -> Bool { room.contains("-") }

    /// The map's name for `room`, only when it adds something: the room is a code, the name is not
    /// empty and it is not the code again.
    static func mapName(room: String, name: String?) -> String? {
        guard isRoomCode(room), let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              name.caseInsensitiveCompare(room) != .orderedSame else { return nil }
        return name
    }

    /// "Sin salón asignado", "Salón 405", "Salón 405 · Edificio Central", "Sala de música" or
    /// "Sala de música · Edificio Central": the same table as Android.
    static func text(room: String?, name: String?, place: String?) -> String {
        guard let room else { return "Sin salón asignado" }
        let lead = name ?? "Salón \(room)"
        guard let place, !place.isEmpty else { return lead }
        return "\(lead) · \(place)"
    }
}

/// The names the map gave to rooms, asked once per room and shared by Inicio and Horario. The room
/// is drawn with SINU's code at once and the name replaces it when it arrives; a map that does not
/// know the room, or does not answer, leaves the code.
@Observable
@MainActor
final class RoomNames {
    private(set) var names: [String: String] = [:]
    private var asked: Set<String> = []
    private let map: MapService

    init(map: MapService) { self.map = map }

    static func key(building: String, room: String) -> String { "\(building)/\(room)" }

    /// The map's name for this class's room, once it is known.
    func name(for occurrence: ClassOccurrence) -> String? {
        guard let building = occurrence.buildingCode, let room = occurrence.room else { return nil }
        return names[Self.key(building: building, room: room)]
    }

    /// Asks the room codes among `classes`, each once. Not found stays asked; a map that could not
    /// answer is asked again on a later appearance.
    func ensure(day classes: [ClassOccurrence]) async {
        for occurrence in classes {
            guard let building = occurrence.buildingCode, let room = occurrence.room, RoomText.isRoomCode(room) else { continue }
            let key = Self.key(building: building, room: room)
            guard !asked.contains(key) else { continue }
            asked.insert(key)
            do {
                let space = try await map.space(room: room, buildingCode: building)
                if let name = RoomText.mapName(room: room, name: space.name) { names[key] = name }
            } catch APIError.notFound {
                // The map does not know this room: SINU's code stays.
            } catch {
                asked.remove(key)
            }
        }
    }
}
