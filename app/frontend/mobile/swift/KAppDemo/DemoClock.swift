import Foundation

/// The day the demo lives in, whatever the phone's clock says: Monday 21 September 2026, the week the
/// contract's timetable example describes, the same day Android's demo uses. The time starts at 17:46
/// and then moves like any clock, so "En 30 minutos" counts down while the screen is open.
///
/// Monday holds the Laboratorio de Sistemas in Casa Medio Universitario until 17:45 and, in the Edificio
/// Central, Desarrollo de Aplicaciones at 18:15. Opening just after the first, Inicio has a next class in
/// another building, and with it the advice to leave, which lasts until 18:11. (Android opens at 10:00 and
/// never moves: it has no use for the walk between buildings.)
enum DemoClock {
    /// The moment the demo opens at: 17:46 of that day in `timeZone`, the phone's own, which is how the
    /// timetable reads days. The calendar is always the Gregorian one: a phone set to the Buddhist or the
    /// Japanese calendar would otherwise read "2026" as another year.
    static func start(in timeZone: TimeZone = .current) -> Date {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return gregorian.date(from: DateComponents(year: 2026, month: 9, day: 21, hour: 17, minute: 46))!
    }

    /// Makes the app's clock start at `start` and move from there. Once, at launch.
    static func install(at real: Date = Date(), in timeZone: TimeZone = .current) {
        AppClock.offset = start(in: timeZone).timeIntervalSince(real)
    }
}
