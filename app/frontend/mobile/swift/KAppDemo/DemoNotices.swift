import Foundation

/// Invented notices for the demo build, around its own day. Only here: the normal app has no source of notices.
struct DemoNotices: NoticesSource {
    func notices() async throws -> [Notice] { Self.examples(from: DemoClock.start()) }

    static func examples(from start: Date) -> [Notice] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let today = calendar.startOfDay(for: start)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }
        return [
            Notice(
                id: "demo-inscripcion", title: "Inscripción de ejemplo", text: "Texto de ejemplo: qué hay que hacer y dónde se hace.",
                publisher: "Dependencia de ejemplo", category: "Académico", symbol: "calendar", published: day(-1), deadline: day(3),
                link: URL(string: "https://example.com")
            ),
            Notice(
                id: "demo-biblioteca", title: "Horario de biblioteca de ejemplo", text: "Texto de ejemplo de un cambio.",
                publisher: "Biblioteca", category: "Biblioteca", symbol: "clock", published: day(0)
            ),
            Notice(
                id: "demo-campus", title: "Aviso de ejemplo", text: "Texto corto de ejemplo.",
                publisher: "Dependencia de ejemplo", category: "Campus", symbol: "wrench.and.screwdriver", published: day(-2)
            ),
            Notice(
                id: "demo-convocatoria", title: "Convocatoria de ejemplo", text: "Texto de ejemplo.",
                publisher: "Bienestar", category: "Bienestar", symbol: "megaphone", published: day(-20), deadline: day(-9)
            ),
        ]
    }
}
