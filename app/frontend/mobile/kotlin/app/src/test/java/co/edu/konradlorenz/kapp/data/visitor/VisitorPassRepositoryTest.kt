package co.edu.konradlorenz.kapp.data.visitor

import co.edu.konradlorenz.kapp.data.network.AuthApi
import co.edu.konradlorenz.kapp.data.network.HealthStatus
import co.edu.konradlorenz.kapp.data.network.MicrosoftSignInRequest
import co.edu.konradlorenz.kapp.data.network.RefreshRequest
import co.edu.konradlorenz.kapp.data.network.TokenResponse
import co.edu.konradlorenz.kapp.data.network.VisitorPassRedemptionRequest
import co.edu.konradlorenz.kapp.data.session.ProfileRole
import co.edu.konradlorenz.kapp.data.session.Session
import co.edu.konradlorenz.kapp.data.session.SessionManager
import co.edu.konradlorenz.kapp.data.session.SessionStore
import java.io.IOException
import kotlinx.coroutines.runBlocking
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response

/** Redeeming a visitor pass, and how a `409` from the redeem endpoint becomes what Invitación says. */
class VisitorPassRepositoryTest {

    private fun conflict(issue: String) =
        """{"status":409,"error":"Conflict","details":[{"field":"reason","issue":"$issue"}]}"""

    private val request = VisitorPassRedemptionRequest("CC", "1000000001", "Ana Prueba")
    private val store = MemoryStore()
    private val auth = FakeAuth()
    private val session = SessionManager(auth, store, now = { 1_000_000L })
    private val repository = VisitorPassRepository(auth, session)

    @Test
    fun `the reason in the details tells a used pass from an expired one`() {
        assertEquals(Redemption.AlreadyUsed, VisitorPassRepository.conflictOf(conflict("already-redeemed")))
        assertEquals(Redemption.Expired, VisitorPassRepository.conflictOf(conflict("expired")))
    }

    @Test
    fun `an unknown reason or an unreadable body is a plain failure`() {
        assertEquals(Redemption.Failed, VisitorPassRepository.conflictOf(conflict("something-new")))
        assertEquals(Redemption.Failed, VisitorPassRepository.conflictOf("""{"status":409}"""))
        assertEquals(Redemption.Failed, VisitorPassRepository.conflictOf("<html>"))
        assertEquals(Redemption.Failed, VisitorPassRepository.conflictOf(null))
    }

    @Test
    fun `a redeemed pass becomes a visitor session for the map, kept for 24 hours`() = runBlocking {
        assertEquals(Redemption.Redeemed, repository.redeem("KL-V-7K2M-QX9P", request))

        assertEquals(listOf("KL-V-7K2M-QX9P" to request), auth.redeemed)
        val visit = session.session.value
        assertEquals(ProfileRole.Guest, visit?.profileRole)
        assertEquals(1_000_000L + 86_400_000L, visit?.visitorPassEndsAt)
        assertEquals(visit, store.saved)
    }

    @Test
    fun `each refusal says why, and starts no session`() = runBlocking {
        val answers = listOf(
            HttpException(Response.error<Any>(404, "".toResponseBody())) to Redemption.NotFound,
            HttpException(Response.error<Any>(409, conflict("already-redeemed").toResponseBody())) to Redemption.AlreadyUsed,
            HttpException(Response.error<Any>(409, conflict("expired").toResponseBody())) to Redemption.Expired,
            HttpException(Response.error<Any>(400, "".toResponseBody())) to Redemption.Failed,
            HttpException(Response.error<Any>(503, "".toResponseBody())) to Redemption.Failed,
            IOException("offline") to Redemption.Offline,
        )
        for ((error, expected) in answers) {
            auth.error = error
            assertEquals(expected, repository.redeem("KL-V-7K2M-QX9P", request))
            assertNull(session.session.value)
            assertNull(store.saved)
        }
    }

    private class MemoryStore : SessionStore {
        var saved: Session? = null
        override fun read() = saved
        override fun write(session: Session) {
            saved = session
        }
        override fun clear() {
            saved = null
        }
    }

    private class FakeAuth : AuthApi {
        var error: Exception? = null
        val redeemed = mutableListOf<Pair<String, VisitorPassRedemptionRequest>>()

        override suspend fun health() = HealthStatus("UP")

        override suspend fun signInWithMicrosoft(request: MicrosoftSignInRequest): TokenResponse = error("not used here")

        override suspend fun refresh(request: RefreshRequest): TokenResponse = error("not used here")

        override suspend fun logout(request: RefreshRequest): Response<Unit> = error("not used here")

        override suspend fun redeemVisitorPass(code: String, request: VisitorPassRedemptionRequest): TokenResponse {
            error?.let { throw it }
            redeemed += code to request
            return TokenResponse(
                accessToken = "visitor-access",
                tokenType = "Bearer",
                expiresIn = 86_400,
                userId = "visitor:9c1f0a72",
                roles = listOf("ROLE_GUEST"),
            )
        }
    }
}
