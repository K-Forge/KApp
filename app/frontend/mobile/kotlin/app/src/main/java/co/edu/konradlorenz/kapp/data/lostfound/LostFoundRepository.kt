package co.edu.konradlorenz.kapp.data.lostfound

import co.edu.konradlorenz.kapp.data.network.KAppApi
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import retrofit2.HttpException
import java.io.IOException
import java.time.Instant

/**
 * Lost and found for a member: what the screens call. Every method answers a [LostFoundResult];
 * none throws, and none turns a failure into an empty list.
 *
 * Nothing here keeps a copy of a list or a code: the screens hold what they show for as long as
 * they show it.
 */
class LostFoundRepository(private val api: LostFoundApi) {

    suspend fun categories() = attempt { api.categories().items }

    suspend fun items(filter: ItemFilter = ItemFilter(), cursor: String? = null) =
        attempt { api.items(PAGE_SIZE, cursor, filter.categoryCode, filter.buildingCode) }

    suspend fun myHandIns(cursor: String? = null) = attempt { api.myHandIns(PAGE_SIZE, cursor) }

    suspend fun myClaims(cursor: String? = null) = attempt { api.myClaims(PAGE_SIZE, cursor) }

    suspend fun claim(itemId: String, description: String) =
        attempt { api.claim(itemId, ClaimRequest(description.trim())) }

    suspend fun cancelClaim(claimId: String) = attempt { api.cancelClaim(claimId) }

    /** The code is in the result of this call and nowhere else: the caller shows it and drops it. */
    suspend fun deliveryCode(claimId: String): LostFoundResult<IssuedCode> = attempt {
        val response = api.deliveryCode(claimId)
        if (!response.isSuccessful) throw HttpException(response)
        val body = response.body() ?: error("a 201 with no code")
        IssuedCode(
            code = body.code,
            expiresAt = runCatching { Instant.parse(body.expiresAt) }.getOrNull(),
            // The server's own clock, from the answer: the phone's may be minutes or hours off.
            serverTime = response.headers().getInstant("Date"),
        )
    }

    /** A `403` here is the code's: one answer for wrong, expired and used. */
    suspend fun handIn(request: HandInRequest) = attempt(codeRefusal = true) { api.handIn(request) }

    /**
     * Runs one call and says how it went; the others are written with it. It is open so the
     * screens can read what lost and found shares with the map (the buildings) in the same terms.
     */
    suspend fun <T> attempt(codeRefusal: Boolean = false, block: suspend () -> T): LostFoundResult<T> = try {
        LostFoundResult.Ok(block())
    } catch (e: CancellationException) {
        throw e
    } catch (e: HttpException) {
        LostFoundResult.Failed(
            problemOf(
                status = e.code(),
                retryAfter = e.response()?.headers()?.get("Retry-After"),
                body = runCatching { e.response()?.errorBody()?.string() }.getOrNull(),
                codeRefusal = codeRefusal,
            ),
        )
    } catch (_: IOException) {
        LostFoundResult.Failed(LostFoundProblem.Offline)
    } catch (_: Exception) {
        // An answer that does not parse, or anything unforeseen.
        LostFoundResult.Failed(LostFoundProblem.Failed)
    }

    companion object {
        const val PAGE_SIZE = 20

        /**
         * A refusal, as a [LostFoundProblem]. Pure, so every status the contract names is tested
         * without a network. [retryAfter] is the header as sent; [codeRefusal] is set for the
         * hand-in, where a `403` is the code's.
         */
        fun problemOf(status: Int, retryAfter: String?, body: String?, codeRefusal: Boolean = false): LostFoundProblem {
            val seconds = retryAfter?.trim()?.toIntOrNull()?.takeIf { it >= 0 }
            return when (status) {
                400, 422 -> invalid(body)
                401 -> LostFoundProblem.SignedOut
                403 -> if (codeRefusal) LostFoundProblem.CodeRejected else LostFoundProblem.Forbidden
                404 -> LostFoundProblem.NotFound
                409 -> LostFoundProblem.Conflict
                429 -> LostFoundProblem.Throttled(seconds)
                502, 504 -> LostFoundProblem.Unavailable
                // The service's own 503 says when to come back; the gateway's, with nothing behind
                // the route, does not.
                503 -> if (seconds != null) LostFoundProblem.Busy(seconds) else LostFoundProblem.Unavailable
                else -> LostFoundProblem.Failed
            }
        }

        private fun invalid(body: String?): LostFoundProblem.Invalid {
            val error = runCatching { KAppApi.json.parseToJsonElement(body.orEmpty()).jsonObject }.getOrNull()
            val message = error?.get("message")?.let { runCatching { it.jsonPrimitive.content }.getOrNull() }
            val field = (error?.get("details") as? JsonArray)?.firstNotNullOfOrNull { detail ->
                (detail as? JsonObject)?.get("field")?.let { runCatching { it.jsonPrimitive.content }.getOrNull() }
            }
            return LostFoundProblem.Invalid(field, message)
        }
    }
}

/** What the list of objects is filtered by. A cursor belongs to one filter: a new one starts again. */
data class ItemFilter(val categoryCode: String? = null, val buildingCode: String? = null)
