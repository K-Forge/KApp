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

    /// The room as a block of its own says it: the code printed on the door; without one, SINU's door number or the
    /// map's name. SINU's internal code ("P2-SALA-COMPUTO-1") only when the map has neither.
    static func shown(room: String?, doorCode: String?, name: String?) -> String? {
        if let door = doorCode?.trimmingCharacters(in: .whitespacesAndNewlines), !door.isEmpty { return door }
        guard let room else { return nil }
        return mapName(room: room, name: name) ?? room
    }

    /// "405 · Central": for a line that has a place icon before it.
    static func short(room: String?, name: String?, place: String?) -> String {
        guard let room else { return "Sin salón asignado" }
        let lead = name ?? room
        guard let place, !place.isEmpty else { return lead }
        let building = place.hasPrefix("Edificio ") ? String(place.dropFirst("Edificio ".count)) : place
        return "\(lead) · \(building)"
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
///
/// Each question is its own task, kept by key: whoever asks while it is out waits for that same
/// task, and a view that goes away (its `.task` cancelled) does not cancel it for the others.
@Observable
@MainActor
final class RoomNames {
    private(set) var names: [String: String] = [:]
    /// Rooms the map answered, with a name or a 404: not asked again.
    private var answered: Set<String> = []
    @ObservationIgnored private var inFlight: [String: Task<Void, Never>] = [:]
    private let map: MapService

    init(map: MapService) { self.map = map }

    static func key(building: String, room: String) -> String { "\(building)/\(room)" }

    /// The room codes of `classes` the map could name, as one string. A view asks again when it
    /// changes: a room or a building moved by a new reading changes it, a class that stays does not.
    static func askKey(_ classes: [ClassOccurrence]) -> String {
        Set(classes.compactMap { occurrence -> String? in
            guard let building = occurrence.buildingCode, let room = occurrence.room, RoomText.isRoomCode(room) else { return nil }
            return key(building: building, room: room)
        }).sorted().joined(separator: ",")
    }

    /// The map's name for this class's room, once it is known.
    func name(for occurrence: ClassOccurrence) -> String? {
        guard let building = occurrence.buildingCode, let room = occurrence.room else { return nil }
        return names[Self.key(building: building, room: room)]
    }

    /// Asks the room codes among `classes`, all at once and each once, and returns when they are
    /// answered. Not found stays answered; a map that could not answer is asked again later.
    func ensure(day classes: [ClassOccurrence]) async {
        var waiting: [Task<Void, Never>] = []
        var seen: Set<String> = []
        for occurrence in classes {
            guard let building = occurrence.buildingCode, let room = occurrence.room, RoomText.isRoomCode(room) else { continue }
            let key = Self.key(building: building, room: room)
            guard seen.insert(key).inserted, !answered.contains(key) else { continue }
            if let running = inFlight[key] {
                waiting.append(running)
            } else {
                let task = Task { await self.ask(room: room, building: building, key: key) }
                inFlight[key] = task
                waiting.append(task)
            }
        }
        for task in waiting { await task.value }
    }

    private func ask(room: String, building: String, key: String) async {
        defer { inFlight[key] = nil }
        do {
            let space = try await map.space(room: room, buildingCode: building)
            answered.insert(key)
            if let name = RoomText.mapName(room: room, name: space.name) { names[key] = name }
        } catch APIError.notFound {
            answered.insert(key)
        } catch {
            // Not answered: a later appearance asks again.
        }
    }
}
