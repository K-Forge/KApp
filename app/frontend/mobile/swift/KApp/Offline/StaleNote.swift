import Foundation

/// What a screen says over a reading it could not refresh: always from when it is.
enum StaleNote {
    static func text(readAt: Date, today: Date, calendar: ScheduleCalendar) -> String {
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: readAt)
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        let when = calendar.isSameDay(readAt, today)
            ? "hoy a las \(time)"
            : "el \(ScheduleText.range(readAt, readAt, calendar).components(separatedBy: " –")[0]) a las \(time)"
        return "Sin conexión. Esto es lo último que se leyó, \(when)."
    }
}
