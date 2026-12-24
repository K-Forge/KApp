package co.edu.konradlorenz.kapp.data.map

import co.edu.konradlorenz.kapp.data.schedule.MapApi
import java.io.IOException
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import retrofit2.HttpException
import retrofit2.http.GET
import retrofit2.http.Query

/**
 * docs/api/map.openapi.yaml, the two calls the search uses. Open to every role, a visitor's
 * included. The search matches whole words, not prefixes: `sistemas` finds the lab, `sistem` does
 * not.
 */
interface SearchApi {

    /** Spaces matching [q] (at least 2 characters), by descending relevance, and/or of one [type]. */
    @GET("api/map/spaces/search")
    suspend fun search(
        @Query("q") q: String?,
        @Query("type") type: String?,
        @Query("page") page: Int,
        @Query("size") size: Int,
    ): SpacePage

    /** The catalogue of space types, which the portal adds to: the shortcuts come out of it. */
    @GET("api/map/space-types")
    suspend fun spaceTypes(): List<SpaceType>
}

/** `PageResponse`: one page of spaces. An empty page is a normal answer. */
@Serializable
data class SpacePage(
    val content: List<SpaceHit> = emptyList(),
    val page: Int = 0,
    val totalElements: Int = 0,
    val last: Boolean = true,
)

/**
 * A `Space` as a search lists it, as far as a result reads it. [code] is the building's internal
 * identifier: it is what the map is asked for the room with, and is never shown. A space that is
 * inventoried but not drawn has neither [shape] nor [bounds].
 */
@Serializable
data class SpaceHit(
    val code: String,
    /** Exactly as printed on the door; absent when the door has no number. */
    val doorCode: String? = null,
    val name: String? = null,
    val typeCode: String,
    val typeName: String? = null,
    val buildingCode: String,
    val floorCode: String,
    val shape: List<MapPoint> = emptyList(),
    val bounds: MapBounds? = null,
) {
    /** Whether the plan draws it, which is what lets the app point at it. */
    val placed: Boolean get() = shape.size >= 3 || bounds != null
}

/** One kind of space in the catalogue: `RESTROOM`, "Baño", `FACILITIES`. */
@Serializable
data class SpaceType(val code: String, val name: String, val category: String? = null)

/** A search result, written for a person: the building and the floor by name, never by code. */
data class SearchResult(
    /** What the map is asked for the room with. Not for display. */
    val code: String,
    val buildingCode: String,
    val name: String?,
    val doorCode: String?,
    val typeCode: String,
    val typeName: String?,
    val buildingName: String,
    val floorName: String,
    /** Whether the plan draws it. When not, the result says its exact place is not known yet. */
    val placed: Boolean,
)

/** What one request for a page of results came back with. */
sealed interface SearchOutcome {
    /** [total] counts every page, so "12 de 40" can be said. */
    data class Found(val results: List<SearchResult>, val page: Int, val total: Int, val hasMore: Boolean) : SearchOutcome
    data object Offline : SearchOutcome
    data object Failed : SearchOutcome
}

/**
 * Searches the campus: the spaces the map matches, each named with its building and floor. The
 * buildings are read once, when the first results arrive, and again if that read failed; a result
 * whose building cannot be named says the code the buildings list shows, never the internal one.
 */
class CampusSearch(
    private val search: SearchApi,
    private val map: MapApi,
) {

    private val lock = Mutex()
    private var buildings: Map<String, Building>? = null

    /**
     * Page [page] (from 0) of what [query] and/or [type] match. A [query] must already be at least
     * [MIN_QUERY] characters; without one, [type] lists every space of that type.
     */
    suspend fun search(query: String?, type: String?, page: Int = 0): SearchOutcome = try {
        val answer = search.search(query, type, page, PAGE_SIZE)
        val known = buildings()
        SearchOutcome.Found(
            results = answer.content.map { it.toResult(known) },
            page = answer.page,
            total = answer.totalElements,
            hasMore = !answer.last,
        )
    } catch (e: CancellationException) {
        throw e
    } catch (_: HttpException) {
        SearchOutcome.Failed
    } catch (_: IOException) {
        SearchOutcome.Offline
    } catch (_: Exception) {
        SearchOutcome.Failed
    }

    /** The catalogue, or `null` when it cannot be read: the screen then has no shortcuts, and still searches. */
    suspend fun types(): List<SpaceType>? = try {
        search.spaceTypes()
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        null
    }

    private suspend fun buildings(): Map<String, Building> = lock.withLock {
        buildings ?: try {
            map.buildings().associateBy { it.code }.also { buildings = it }
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            emptyMap()
        }
    }

    private fun SpaceHit.toResult(known: Map<String, Building>): SearchResult {
        val building = known[buildingCode]
        return SearchResult(
            code = code,
            buildingCode = buildingCode,
            name = name?.takeIf { it.isNotBlank() },
            doorCode = doorCode?.takeIf { it.isNotBlank() },
            typeCode = typeCode,
            typeName = typeName?.takeIf { it.isNotBlank() },
            buildingName = building?.name ?: buildingCode,
            floorName = building?.floors?.firstOrNull { it.code == floorCode }?.name ?: floorCode,
            placed = placed,
        )
    }

    companion object {
        const val PAGE_SIZE = 20

        /** The contract's `minLength` for `q`. */
        const val MIN_QUERY = 2

        /**
         * What a person typed, ready to ask with: surrounding and repeated spaces dropped. `null`
         * when it is too short to ask - the API would answer `400`.
         */
        fun normalise(typed: String): String? =
            typed.trim().replace(Regex("\\s+"), " ").takeIf { it.length >= MIN_QUERY }
    }
}
