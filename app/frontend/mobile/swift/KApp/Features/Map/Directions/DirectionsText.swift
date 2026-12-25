import Foundation

/// The words of "Cómo llegar", in the app's Spanish (tú). Pure functions of the answer: the names of
/// buildings, floors, entrances and stairs are the map's and are written as it sends them, never
/// from this file. Only what the map knows is said; what it does not know is said as not known.
/// The same sentences as Android's `DirectionsText`.
enum DirectionsText {

    /// What the room is called: its door number, or its name when the door has none.
    static func roomLabel(_ destination: Destination) -> String {
        destination.doorCode.map { "el salón \($0)" } ?? destination.name
    }

    static func step(_ step: DirectionStep, in directions: Directions, wingName: String? = nil) -> String {
        switch step {
        case .walkToBuilding(let address):
            return "Camina hasta \(directions.destination.buildingName)\(address.map { ", \($0)" } ?? "")."
        case .enter(let floorName, let entrances):
            if entrances.isEmpty { return "Entra al edificio. El mapa aún no tiene registrada su entrada." }
            return "Entra por \(alternatives(entrances.map(\.name)))\(floorName.map { " (\($0))" } ?? "")."
        case .takeVertical(let from, let to, let options):
            let route = from != nil && to != nil ? "Ve de \(from!) a \(to!)." : "Cambia de piso."
            return "\(route) Puedes usar: \(alternatives(options.map(\.name)))."
        case .findSpace(let floorName, let wing):
            return findSpace(floorName: floorName, wing: wing, directions, wingName)
        case .unknown:
            return "Hay un paso más que esta versión de KApp no sabe explicar."
        }
    }

    /// The last step ends at the place. What the map does not know about the room is the precision's
    /// line, said once above the steps, not repeated here.
    private static func findSpace(floorName: String?, wing: String?, _ directions: Directions, _ wingName: String?) -> String {
        let room = roomLabel(directions.destination)
        let where_ = floorName ?? directions.destination.buildingName
        let wingText = (wingName ?? wing.map { "ala \($0)" }).map { ", \($0)" } ?? ""
        let capital = room.prefix(1).uppercased() + room.dropFirst()
        switch directions.precision {
        case .room: return "Busca \(room) en \(where_)\(wingText)."
        case .wing: return "\(capital) está en \(where_)\(wingText)."
        case .floor: return "\(capital) está en \(where_)."
        case .building: return "\(capital) está en \(directions.destination.buildingName)."
        }
    }

    /// How sure the route is, in one sentence the screen shows above the steps.
    static func precision(_ precision: Precision) -> String {
        switch precision {
        case .room: "El salón está ubicado en el plano."
        case .wing: "Sabemos el piso y el ala, pero no el lugar exacto del salón."
        case .floor: "Sabemos el piso, pero no el lugar exacto del salón."
        case .building: "Solo sabemos el edificio, no el piso ni el lugar del salón."
        }
    }

    /// "aprox. 4 min caminando": an estimate, and it says so.
    static func walk(_ walk: Walk) -> String { "aprox. \(walk.minutes) min caminando" }

    /// The state of the "Sin escaleras" answer. `unknown` is never turned into a promise.
    static func stepFree(_ stepFree: StepFree) -> String {
        switch stepFree {
        case .yes: "Se puede llegar sin escaleras."
        case .no: "Para llegar hay que usar escaleras."
        case .unknown: "Nadie ha comprobado todavía que todo el camino sea sin escaleras."
        }
    }

    /// Alternatives, not a checklist: "a", "a o b", "a, b o c"; "u" before a name that starts with o or ho.
    static func alternatives(_ items: [String]) -> String {
        guard items.count >= 2, let last = items.last else { return items.first ?? "" }
        let lower = last.lowercased()
        let or = lower.hasPrefix("o") || lower.hasPrefix("ho") ? "u" : "o"
        return items.dropLast().joined(separator: ", ") + " \(or) " + last
    }
}

/// What the directions screen writes for an answer, as plain text in the order it is shown.
struct DirectionsLines: Equatable {
    /// How exactly the map knows the room.
    let precision: String
    /// The steps, in order, with the walk's estimate on the one that walks.
    let steps: [String]
    /// The answer about stairs, or nil when nothing was asked and the map has nothing to tell.
    let stepFree: String?
}

extension Directions {
    /// `stepFreeAsked` is the "Sin escaleras" switch. With it off an unknown answer is not mentioned,
    /// because nothing was asked; with it on, `unknown` is said out loud, and so is any answer the map gave.
    func lines(stepFreeAsked: Bool, wingName: String? = nil) -> DirectionsLines {
        DirectionsLines(
            precision: DirectionsText.precision(precision),
            steps: steps.map { step in
                let sentence = DirectionsText.step(step, in: self, wingName: wingName)
                if case .walkToBuilding = step, let walk { return "\(sentence) Son \(DirectionsText.walk(walk))." }
                return sentence
            },
            stepFree: stepFreeAsked || stepFree != .unknown ? DirectionsText.stepFree(stepFree) : nil
        )
    }
}
