package co.edu.konradlorenz.kapp.data.demo

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The demo's week answers the week asked for, with the same classes (as iOS's `DemoWeek`). */
class DemoWeekTest {

    private val example = File("src/demo/assets/demo/get/api/schedule/me/week.json").readText()

    private fun week(date: String?): JsonObject = Json.parseToJsonElement(DemoWeek.answer(example, date)!!).jsonObject

    @Test
    fun `the next week has its own dates and the same classes`() {
        val next = week("2026-09-30")
        assertEquals("2026-09-28", next["weekStart"]!!.jsonPrimitive.content)
        assertEquals("2026-10-04", next["weekEnd"]!!.jsonPrimitive.content)
        assertEquals(2, (next["days"]!!.jsonObject["MONDAY"] as JsonArray).size)
    }

    @Test
    fun `any day of the week gives the same Monday to Sunday`() {
        for (day in listOf("2026-09-21", "2026-09-24", "2026-09-27")) {
            assertEquals(day, "2026-09-21", week(day)["weekStart"]!!.jsonPrimitive.content)
            assertEquals(day, "2026-09-27", week(day)["weekEnd"]!!.jsonPrimitive.content)
        }
    }

    @Test
    fun `a week across the new year and a leap day`() {
        assertEquals("2026-12-28", week("2026-12-31")["weekStart"]!!.jsonPrimitive.content)
        assertEquals("2027-01-03", week("2026-12-31")["weekEnd"]!!.jsonPrimitive.content)
        assertEquals("2028-02-28", week("2028-02-29")["weekStart"]!!.jsonPrimitive.content)
    }

    @Test
    fun `anything that is not a date is not answered`() {
        assertNull(DemoWeek.answer(example, null))
        assertNull(DemoWeek.answer(example, "tomorrow"))
        assertNull(DemoWeek.answer("not json", "2026-09-30"))
    }
}
