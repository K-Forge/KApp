package co.edu.konradlorenz.kapp.ui.profile

import android.graphics.Bitmap
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import co.edu.konradlorenz.kapp.KAppApplication
import co.edu.konradlorenz.kapp.data.profile.LocalAvatar
import co.edu.konradlorenz.kapp.data.profile.PictureProblem
import co.edu.konradlorenz.kapp.data.profile.PictureResult
import co.edu.konradlorenz.kapp.data.profile.ProfileRepository
import co.edu.konradlorenz.kapp.data.profile.ProfileState
import co.edu.konradlorenz.kapp.data.profile.cropPhoto
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Perfil: the profile [repository] already holds, the one edit user 1.0.0 allows - the picture -
 * and signing out.
 */
class ProfileViewModel(
    private val repository: ProfileRepository,
    private val signOutOfEverything: suspend () -> Unit,
    private val localAvatar: LocalAvatar? = null,
    private val decodePicture: (Uri) -> PictureResult = { PictureResult.Problem(PictureProblem.Unreadable) },
    /** Where the work runs; the view model's own scope unless a test brings one. */
    private val scope: CoroutineScope? = null,
    /** Where a picture is read; a test reads it where it stands. */
    private val reading: CoroutineDispatcher = Dispatchers.IO,
) : ViewModel() {

    private val work: CoroutineScope get() = scope ?: viewModelScope

    val profile: StateFlow<ProfileState> = repository.state

    /** The photo picked on this phone for the signed-in account, if there is one (issue #178). */
    var localPhoto by mutableStateOf<ImageBitmap?>(null)
        private set

    /** The whole picture being adjusted, while Ajustar is open. */
    var adjusting by mutableStateOf<Bitmap?>(null)
        private set

    /** Why the last picked picture could not be used, so Perfil can say so. Cleared by the next attempt. */
    var pickProblem by mutableStateOf<PictureProblem?>(null)
        private set

    private val userId: String?
        get() = (profile.value as? ProfileState.Ready)?.profile?.id

    init {
        // Whoever is signed in, their own photo: read again whenever the profile changes.
        work.launch {
            profile.collect { state ->
                val id = (state as? ProfileState.Ready)?.profile?.id
                localPhoto = id?.let { withContext(Dispatchers.IO) { localAvatar?.photo(it) }?.asImageBitmap() }
            }
        }
    }

    /** A picture came back from the photo picker: Ajustar opens on it. */
    fun onPicked(uri: Uri) = pick { decodePicture(uri) }

    /** Reads a picked picture with [decode], off the main thread: Ajustar opens on it, or Perfil says what is wrong with it. */
    internal fun pick(decode: () -> PictureResult) {
        pickProblem = null
        work.launch {
            when (val result = withContext(reading) { decode() }) {
                is PictureResult.Picture -> adjusting = result.bitmap
                is PictureResult.Problem -> pickProblem = result.problem
            }
        }
    }

    /** Ajustar again, from the whole picture the current photo was cropped from. */
    fun adjust() {
        val id = userId ?: return
        work.launch {
            adjusting = withContext(Dispatchers.IO) { localAvatar?.original(id) }
        }
    }

    fun cancelAdjust() {
        adjusting = null
    }

    /** Ajustar's Guardar: crops the picture as framed and keeps it on this phone. */
    fun saveCrop(crop: AvatarCrop) {
        val id = userId ?: return
        val original = adjusting ?: return
        adjusting = null
        work.launch {
            val photo = withContext(Dispatchers.Default) { cropPhoto(original, crop.sourceSquare()) }
            withContext(Dispatchers.IO) { localAvatar?.save(id, photo, original) }
            localPhoto = photo.asImageBitmap()
        }
    }

    /** Quitar foto: the one on this phone, and the server's when there is one. */
    fun removePhoto() {
        val id = userId ?: return
        localAvatar?.remove(id)
        localPhoto = null
        if ((profile.value as? ProfileState.Ready)?.profile?.avatarUrl != null) removeAvatar()
    }

    /** True while the picture is being removed, so the button cannot fire twice. */
    var removingAvatar by mutableStateOf(false)
        private set

    /** The last removal failed. Cleared by the next attempt. */
    var avatarError by mutableStateOf(false)
        private set

    var signingOut by mutableStateOf(false)
        private set

    fun retry() {
        work.launch { repository.load() }
    }

    fun removeAvatar() {
        if (removingAvatar) return
        removingAvatar = true
        avatarError = false
        work.launch {
            avatarError = !repository.removeAvatar()
            removingAvatar = false
        }
    }

    /** The navigation takes the person to the login once the session is gone. */
    fun signOut() {
        if (signingOut) return
        signingOut = true
        work.launch { signOutOfEverything() }
    }

    companion object {
        val Factory = viewModelFactory {
            initializer {
                val container = (this[APPLICATION_KEY] as KAppApplication).container
                ProfileViewModel(container.profile, container::signOut, container.localAvatar, container.decodePicture)
            }
        }
    }
}
