package co.edu.konradlorenz.kapp.ui.profile

import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.network.AuthApi
import co.edu.konradlorenz.kapp.data.network.HealthStatus
import co.edu.konradlorenz.kapp.data.network.MicrosoftSignInRequest
import co.edu.konradlorenz.kapp.data.network.RefreshRequest
import co.edu.konradlorenz.kapp.data.network.TokenResponse
import co.edu.konradlorenz.kapp.data.network.UserApi
import co.edu.konradlorenz.kapp.data.network.UserProfile
import co.edu.konradlorenz.kapp.data.network.UserProfileUpdate
import co.edu.konradlorenz.kapp.data.network.VisitorPassRedemptionRequest
import co.edu.konradlorenz.kapp.data.profile.PictureProblem
import co.edu.konradlorenz.kapp.data.profile.PictureResult
import co.edu.konradlorenz.kapp.data.profile.ProfileRepository
import co.edu.konradlorenz.kapp.data.session.Session
import co.edu.konradlorenz.kapp.data.session.SessionManager
import co.edu.konradlorenz.kapp.data.session.SessionStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import retrofit2.Response

/** What Perfil does when the photo picker hands back a picture that cannot be used (#296). */
class ProfileViewModelTest {

    private var answer: PictureResult = PictureResult.Problem(PictureProblem.Unreadable)
    private var asked = 0

    private val model = ProfileViewModel(
        repository = ProfileRepository(NoUsers, SessionManager(NoAuth, NoStore), prefer = { null }),
        signOutOfEverything = {},
        scope = CoroutineScope(Dispatchers.Unconfined),
        reading = Dispatchers.Unconfined,
    )

    // A Uri cannot be made without Android, so the tests start at what the view model does with the answer.
    private fun pickAnswer() = model.pick { asked++; answer }

    @Test
    fun `a damaged picture is reported as damaged and Ajustar does not open`() {
        answer = PictureResult.Problem(PictureProblem.Damaged)

        pickAnswer()

        assertEquals(PictureProblem.Damaged, model.pickProblem)
        assertNull(model.adjusting)
    }

    @Test
    fun `a picture too small to use is reported as such`() {
        answer = PictureResult.Problem(PictureProblem.TooSmall)

        pickAnswer()

        assertEquals(PictureProblem.TooSmall, model.pickProblem)
        assertNull(model.adjusting)
    }

    @Test
    fun `the next pick clears the last problem`() {
        answer = PictureResult.Problem(PictureProblem.Damaged)
        pickAnswer()
        answer = PictureResult.Problem(PictureProblem.Unreadable)

        pickAnswer()

        assertEquals(PictureProblem.Unreadable, model.pickProblem)
        assertEquals(2, asked)
    }

    @Test
    fun `each problem says what is wrong with the file, and a removal failure keeps the generic message`() {
        assertEquals(R.string.profile_avatar_damaged, avatarMessage(false, PictureProblem.Damaged))
        assertEquals(R.string.profile_avatar_too_small, avatarMessage(false, PictureProblem.TooSmall))
        assertEquals(R.string.profile_avatar_failed, avatarMessage(false, PictureProblem.Unreadable))
        assertEquals(R.string.profile_avatar_failed, avatarMessage(true, null))
        assertNull(avatarMessage(false, null))
    }

    private object NoUsers : UserApi {
        override suspend fun me(prefer: String?): UserProfile = error("not used here")
        override suspend fun updateMe(update: UserProfileUpdate): UserProfile = error("not used here")
    }

    private object NoAuth : AuthApi {
        override suspend fun health() = HealthStatus("UP")
        override suspend fun signInWithMicrosoft(request: MicrosoftSignInRequest): TokenResponse = error("not used here")
        override suspend fun refresh(request: RefreshRequest): TokenResponse = error("not used here")
        override suspend fun logout(request: RefreshRequest): Response<Unit> = Response.success(204, Unit)
        override suspend fun redeemVisitorPass(code: String, request: VisitorPassRedemptionRequest): TokenResponse =
            error("not used here")
    }

    private object NoStore : SessionStore {
        override fun read(): Session? = null
        override fun write(session: Session) = Unit
        override fun clear() = Unit
    }
}
