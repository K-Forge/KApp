package co.edu.konradlorenz.kapp.ui.map

import java.time.Instant
import java.time.ZoneId

/**
 * When a visitor's pass ends, as Mapa says it: "hoy" or "mañana", at [time] (`HH:mm`). A pass
 * lasts 24 hours, so it always ends today or tomorrow.
 */
data class VisitorPassEnd(val tomorrow: Boolean, val time: String)

fun visitorPassEnd(endsAt: Long, now: Long, zone: ZoneId = ZoneId.systemDefault()): VisitorPassEnd {
    val end = Instant.ofEpochMilli(endsAt).atZone(zone)
    val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
    return VisitorPassEnd(
        tomorrow = end.toLocalDate().isAfter(today),
        time = "%02d:%02d".format(end.hour, end.minute),
    )
}
