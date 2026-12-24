package co.edu.konradlorenz.kapp.data.demo

import java.text.Normalizer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

/** Where the demo's files are: Android's assets in the app, a folder in the tests. */
interface DemoFiles {
    /** The text of the file at [path] under `demo/`, or `null` when there is none. */
    fun read(path: String): String?

    /** The names inside the folder [path], files and folders alike. */
    fun list(path: String): List<String>
}

/**
 * The map's search, answered by the demo with the floors it already carries (#302): the same
 * spaces the floors draw, found by the same rule the API documents - whole words of the door code,
 * name and aliases, ignoring case and accents - and not a result invented for the occasion. It is
 * an approximation of the server's relevance, which the demo has no way to run.
 *
 * The same floors give the catalogue of types and any room's detail, so every result opens.
 */
class DemoSpaces(private val files: DemoFiles) {

    private class Floor(val building: String, val buildingName: String, val campus: String?, val wings: JsonArray, val json: JsonObject) {
        val code = json.str("code").orEmpty()
        val level = json["level"]?.jsonPrimitive?.doubleOrNull ?: 0.0
        val name = json.str("name").orEmpty()
    }

    private class Entry(val floor: Floor, val space: JsonObject, val words: Set<String>, val door: String?) {
        val code = space.str("code").orEmpty()
    }

    private val entries: List<Entry> by lazy {
        files.list("get/api/map/buildings").sorted().flatMap { building ->
            files.list("get/api/map/buildings/$building/floors").filter { it.endsWith(".json") }.mapNotNull { file ->
                val text = files.read("get/api/map/buildings/$building/floors/$file") ?: return@mapNotNull null
                val json = Json.parseToJsonElement(text).jsonObject
                Floor(
                    building = json.str("buildingCode") ?: building,
                    buildingName = json.str("buildingName").orEmpty(),
                    campus = json.str("campus"),
                    wings = json["wings"]?.jsonArray ?: JsonArray(emptyList()),
                    json = json,
                )
            }.sortedBy { it.level }.flatMap { floor ->
                floor.json["spaces"]?.jsonArray.orEmpty().map { it.jsonObject }.sortedBy { it.str("code") }.map { space ->
                    val door = space.str("doorCode")?.takeIf { it.isNotBlank() }
                    val words = buildSet {
                        door?.let { addAll(wordsOf(it)) }
                        space.str("name")?.let { addAll(wordsOf(it)) }
                        space["aliases"]?.jsonArray?.forEach { alias -> alias.jsonPrimitive.contentOrNull?.let { addAll(wordsOf(it)) } }
                    }
                    Entry(floor, space, words, door)
                }
            }
        }
    }

    /** `GET /api/map/space-types`: the types the floors use, by category and then name, as the API orders them. */
    fun types(): String = JsonArray(
        entries.map { it.space }
            .mapNotNull { s ->
                val code = s.str("typeCode") ?: return@mapNotNull null
                Triple(code, s.str("typeName") ?: code, s.str("category") ?: "OTHER")
            }
            .distinct()
            .sortedWith(compareBy({ CATEGORY_ORDER.indexOf(it.third).let { i -> if (i < 0) CATEGORY_ORDER.size else i } }, { it.second }))
            .map { (code, name, category) ->
                buildJsonObject { put("code", code); put("name", name); put("category", category) }
            },
    ).toString()

    /**
     * `GET /api/map/spaces/search`. A [query] matches a space when every one of its words is a whole
     * word of the space's door code, name or aliases; the best matches come first (the door code
     * itself, then the name's start), the rest by building, floor and code.
     */
    fun search(query: String?, type: String?, page: Int, size: Int): String {
        val asked = query?.let(::wordsOf)?.takeIf { it.isNotEmpty() }
        val matches = entries
            .filter { type == null || it.space.str("typeCode") == type }
            .filter { asked == null || it.words.containsAll(asked) }
            .let { found -> if (asked == null) found else found.sortedBy { rank(it, asked) } }
        val pageSize = size.coerceIn(1, 100)
        val from = (page.coerceAtLeast(0) * pageSize).coerceAtMost(matches.size)
        val to = (from + pageSize).coerceAtMost(matches.size)
        val totalPages = (matches.size + pageSize - 1) / pageSize
        return buildJsonObject {
            put("content", JsonArray(matches.subList(from, to).map { it.space }))
            put("page", page.coerceAtLeast(0))
            put("size", pageSize)
            put("totalElements", matches.size)
            put("totalPages", totalPages)
            put("first", page <= 0)
            put("last", to >= matches.size)
        }.toString()
    }

    /**
     * `GET /api/map/spaces/{code}?buildingCode=`: the room with its floor and building, built from
     * the floor that has it, or `null` when no floor does.
     */
    fun detail(buildingCode: String?, code: String): String? {
        val entry = entries.firstOrNull { it.floor.building == buildingCode && it.code == code } ?: return null
        val floor = entry.floor
        return JsonObject(
            entry.space + mapOf(
                "floor" to buildJsonObject {
                    put("code", floor.code)
                    put("name", floor.name)
                    put("level", floor.level)
                },
                "building" to buildJsonObject {
                    put("code", floor.building)
                    put("name", floor.buildingName)
                    floor.campus?.let { put("campus", it) }
                    put("wings", floor.wings)
                },
            ),
        ).toString()
    }

    /** Lower is better: the door code itself, then a name that starts with the query, then the rest. */
    private fun rank(entry: Entry, asked: List<String>): Int = when {
        entry.door != null && wordsOf(entry.door) == asked -> 0
        entry.space.str("name")?.let(::wordsOf)?.take(asked.size) == asked -> 1
        else -> 2
    }

    private fun JsonElement.str() = (this as? JsonPrimitive)?.contentOrNull

    companion object {
        private val CATEGORY_ORDER = listOf("TEACHING", "PUBLIC_SERVICE", "OFFICE", "SOCIAL", "FACILITIES", "CIRCULATION", "OTHER")

        /** The words of [text], lower case and without accents: what "whole words" is judged on. */
        fun wordsOf(text: String): List<String> =
            Normalizer.normalize(text, Normalizer.Form.NFD)
                .replace(Regex("\\p{M}+"), "")
                .lowercase()
                .split(Regex("[^\\p{L}\\p{N}]+"))
                .filter { it.isNotEmpty() }
    }
}

private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.contentOrNull
