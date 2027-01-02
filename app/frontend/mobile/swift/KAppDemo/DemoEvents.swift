import Foundation

/// Invented events for the demo build, around its own day: one on as it opens, at 17:46, and two to come. Only here:
/// the normal app has no source of events and shows none.
struct DemoEvents: CampusEventsSource {
    func events() async throws -> [CampusEvent] { Self.examples(from: DemoClock.start()) }

    static func examples(from start: Date) -> [CampusEvent] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let day = calendar.startOfDay(for: start)
        func at(_ days: Int, _ hour: Int) -> Date {
            calendar.date(byAdding: DateComponents(day: days, hour: hour), to: day)!
        }
        return [
            CampusEvent(
                id: "demo-feria", title: "Feria de ejemplo", starts: at(0, 15), ends: at(0, 19), place: "Plazoleta",
                buildingName: "Edificio Central", buildingCode: "EC", detail: "Evento inventado para la demostración."
            ),
            CampusEvent(
                id: "demo-charla", title: "Charla de ejemplo", starts: at(3, 12), ends: at(3, 14), place: "Aula 405",
                buildingName: "Edificio Central", buildingCode: "EC",
                target: SpaceTarget(buildingCode: "EC", floorCode: "P4", code: "405"), capacity: 40,
                detail: "Texto de ejemplo con lo que pasa y qué conviene llevar."
            ),
            CampusEvent(
                id: "demo-torneo", title: "Torneo de ejemplo", starts: at(5, 14), ends: at(5, 17), place: "Bienestar",
                buildingCode: "BI", detail: "Texto de ejemplo."
            ),
            CampusEvent(
                id: "demo-club", title: "Reunión de ejemplo", starts: at(8, 16), ends: at(8, 18), place: "Aula 405",
                buildingCode: "EC", detail: "Texto de ejemplo."
            ),
        ]
    }
}
