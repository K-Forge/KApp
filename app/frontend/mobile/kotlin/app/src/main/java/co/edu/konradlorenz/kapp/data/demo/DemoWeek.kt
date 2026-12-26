package co.edu.konradlorenz.kapp.data.demo

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

/**
 * `GET /api/schedule/me/week` for any week. The example is one week, but a timetable repeats: the
 * classes sit on weekdays, so the week asked for gets the same classes under its own dates.
 * Answering every request with the example's dates would put the classes of 21 September under
 * other days (the same rule as iOS's `DemoWeek`).
 */
object DemoWeek {

    /**
     * [example] re-dated to the Monday-to-Sunday week that [date] (`YYYY-MM-DD`) falls in, or `null`
     * when [date] is not a date or the file is not a week.
     */
    fun answer(example: String, date: String?): String? {
        val day = runCatching { LocalDate.parse(date.orEmpty()) }.getOrNull() ?: return null
        val week = runCatching { Json.parseToJsonElement(example).jsonObject }.getOrNull() ?: return null
        val monday = day.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        return JsonObject(
            week + mapOf(
                "weekStart" to JsonPrimitive(monday.toString()),
                "weekEnd" to JsonPrimitive(monday.plusDays(6).toString()),
            ),
        ).toString()
    }
}
