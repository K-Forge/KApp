import Foundation

/// The date and time the app lives in. Everything that asks "what day is it" or "what time is it" asks
/// here, so a build can live in another time: the normal app answers with the device's clock, and the
/// demo build (#424) with a day of its own, so its example timetable is always about today.
enum AppClock {

    /// How far this build's time is from the device's. Zero in the normal app; the demo sets it once, at
    /// launch, so its time starts at a chosen moment and then moves like any clock.
    nonisolated(unsafe) static var offset: TimeInterval = 0

    static func now() -> Date { at(Date()) }

    /// The moment the device's `real` is for the app. A view that redraws on the device's clock
    /// (`TimelineView`) passes its date through here.
    static func at(_ real: Date) -> Date { real.addingTimeInterval(offset) }
}
