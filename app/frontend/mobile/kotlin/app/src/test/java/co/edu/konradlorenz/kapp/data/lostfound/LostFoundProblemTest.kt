package co.edu.konradlorenz.kapp.data.lostfound

import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem.Busy
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem.Throttled
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundRepository.Companion.problemOf
import kotlinx.coroutines.runBlocking
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response
import java.io.IOException

/** What each answer of the contract becomes, and above all which ones stay together on purpose. */
class LostFoundProblemTest {

    private fun invalid(field: String, message: String) =
        """{"status":400,"error":"Bad Request","message":"$message","details":[{"field":"$field","issue":"size must be between 10 and 500"}]}"""

    @Test
    fun `a 400 names the field the API names and says its Spanish sentence`() {
        val problem = problemOf(400, null, invalid("place.floorCode", "Ese piso no está en el mapa."))
        assertEquals(LostFoundProblem.Invalid("place.floorCode", "Ese piso no está en el mapa."), problem)
    }

    @Test
    fun `a 400 without details or with an unreadable body still is a 400`() {
        assertEquals(LostFoundProblem.Invalid(null, "Mal."), problemOf(400, null, """{"message":"Mal."}"""))
        assertEquals(LostFoundProblem.Invalid(null, null), problemOf(400, null, "<html>"))
        assertEquals(LostFoundProblem.Invalid(null, null), problemOf(400, null, null))
    }

    @Test
    fun `the 403 of a hand-in is one answer, the code's, whatever it was`() {
        // The body is the same for a wrong, an expired and a used code: nothing here reads it.
        val wrong = problemOf(403, null, """{"message":"El código no es válido."}""", codeRefusal = true)
        val other = problemOf(403, null, """{"message":"otra cosa"}""", codeRefusal = true)
        assertEquals(LostFoundProblem.CodeRejected, wrong)
        assertEquals(wrong, other)
    }

    @Test
    fun `a 403 anywhere else is the account's, not a code`() {
        assertEquals(LostFoundProblem.Forbidden, problemOf(403, null, null))
    }

    @Test
    fun `a 429 carries how long to wait, or null when it cannot be read`() {
        assertEquals(Throttled(540), problemOf(429, "540", null))
        assertEquals(Throttled(540), problemOf(429, " 540 ", null))
        assertEquals(Throttled(null), problemOf(429, null, null))
        assertEquals(Throttled(null), problemOf(429, "Wed, 21 Oct 2026 07:28:00 GMT", null))
        assertEquals(Throttled(null), problemOf(429, "-3", null))
    }

    @Test
    fun `a 503 with Retry-After is busy and one without is not available`() {
        assertEquals(Busy(1), problemOf(503, "1", null))
        assertEquals(LostFoundProblem.Unavailable, problemOf(503, null, """{"message":"This part of KApp is not available right now"}"""))
    }

    @Test
    fun `a 502 and a 504 are not available, never an empty list`() {
        assertEquals(LostFoundProblem.Unavailable, problemOf(502, null, null))
        assertEquals(LostFoundProblem.Unavailable, problemOf(504, null, null))
    }

    @Test
    fun `a 409 names no cause`() {
        // Three open claims, two sent, not in storage, one's own hand-in: one value for all of them.
        assertEquals(LostFoundProblem.Conflict, problemOf(409, null, """{"message":"Esta acción no es posible en el estado actual."}"""))
    }

    @Test
    fun `the rest of the statuses`() {
        assertEquals(LostFoundProblem.NotFound, problemOf(404, null, null))
        assertEquals(LostFoundProblem.SignedOut, problemOf(401, null, null))
        assertEquals(LostFoundProblem.Failed, problemOf(500, null, null))
        assertEquals(LostFoundProblem.Failed, problemOf(418, null, null))
    }

    @Test
    fun `only a lost answer leaves a write in doubt`() {
        assertTrue(LostFoundProblem.Offline.outcomeUnknown)
        assertTrue(LostFoundProblem.Unavailable.outcomeUnknown)
        assertTrue(LostFoundProblem.Failed.outcomeUnknown)
        assertFalse(Busy(1).outcomeUnknown)
        assertFalse(Throttled(9).outcomeUnknown)
        assertFalse(LostFoundProblem.CodeRejected.outcomeUnknown)
        assertFalse(LostFoundProblem.Conflict.outcomeUnknown)
        assertFalse(LostFoundProblem.Invalid("description", null).outcomeUnknown)
    }

    // The repository: what a thrown failure becomes.

    private class Failing(private val error: Throwable) : LostFoundApi by NoApi {
        override suspend fun categories(): CategoryList = throw error
        override suspend fun handIn(request: HandInRequest): HandedInItem = throw error
        override suspend fun deliveryCode(claimId: String): retrofit2.Response<DeliveryCode> = throw error
    }

    private fun http(status: Int, body: String = "", retryAfter: String? = null): HttpException {
        val raw = okhttp3.Response.Builder()
            .request(okhttp3.Request.Builder().url("http://localhost/").build())
            .protocol(okhttp3.Protocol.HTTP_1_1).code(status).message("x")
            .apply { retryAfter?.let { header("Retry-After", it) } }
            .build()
        return HttpException(Response.error<Any>(body.toResponseBody(), raw))
    }

    private val request = HandInRequest("K7QM2XRP", "KEYS", "Llavero azul", PlaceRequest("EC"), "2026-12-22T14:35:00-05:00")

    @Test
    fun `a hand-in refused with 403 is the code's, and the Retry-After of a 429 is read`() = runBlocking {
        val refused = LostFoundRepository(Failing(http(403))).handIn(request)
        assertEquals(LostFoundResult.Failed(LostFoundProblem.CodeRejected), refused)

        val locked = LostFoundRepository(Failing(http(429, retryAfter = "540"))).handIn(request)
        assertEquals(LostFoundResult.Failed(Throttled(540)), locked)
    }

    @Test
    fun `a 403 on a read is the account's`() = runBlocking {
        assertEquals(LostFoundResult.Failed(LostFoundProblem.Forbidden), LostFoundRepository(Failing(http(403))).categories())
    }

    @Test
    fun `a call that never reached a server is offline and a broken answer is a failure`() = runBlocking {
        assertEquals(LostFoundResult.Failed(LostFoundProblem.Offline), LostFoundRepository(Failing(IOException("down"))).categories())
        assertEquals(LostFoundResult.Failed(LostFoundProblem.Failed), LostFoundRepository(Failing(IllegalStateException("bad json"))).categories())
    }

    @Test
    fun `a 409 for a delivery code gives no code`() = runBlocking {
        val result = LostFoundRepository(Failing(http(409))).deliveryCode("b3e8a1d6")
        assertEquals(LostFoundResult.Failed(LostFoundProblem.Conflict), result)
    }

    @Test
    fun `neither a code nor a description reaches a log through toString`() {
        assertFalse(request.toString().contains("K7QM2XRP"))
        assertFalse(request.toString().contains("Llavero"))
        assertFalse(DeliveryCode("6BTH4WNC", "2026-12-23T17:15:00Z").toString().contains("6BTH4WNC"))
        assertFalse(ClaimRequest("Es mío, un llavero azul").toString().contains("llavero"))
    }
}

/** Fails every call that a test does not override. */
internal object NoApi : LostFoundApi {
    override suspend fun categories(): CategoryList = error("not used")
    override suspend fun items(limit: Int?, cursor: String?, categoryCode: String?, buildingCode: String?): Page<PublicItem> = error("not used")
    override suspend fun handIn(request: HandInRequest): HandedInItem = error("not used")
    override suspend fun myHandIns(limit: Int?, cursor: String?): Page<HandedInItem> = error("not used")
    override suspend fun claim(itemId: String, request: ClaimRequest): MyClaim = error("not used")
    override suspend fun myClaims(limit: Int?, cursor: String?): Page<MyClaim> = error("not used")
    override suspend fun cancelClaim(claimId: String): MyClaim = error("not used")
    override suspend fun deliveryCode(claimId: String): retrofit2.Response<DeliveryCode> = error("not used")
}
