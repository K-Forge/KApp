package co.edu.konradlorenz.kapp.ui.profile

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.network.AcademicInfo
import co.edu.konradlorenz.kapp.data.network.UserProfile
import co.edu.konradlorenz.kapp.data.profile.PictureProblem
import co.edu.konradlorenz.kapp.data.profile.ProfileState
import co.edu.konradlorenz.kapp.data.session.ProfileRole
import co.edu.konradlorenz.kapp.ui.common.BandContentHeight
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.common.coverScrolled
import co.edu.konradlorenz.kapp.ui.home.toStudent
import co.edu.konradlorenz.kapp.ui.navigation.BarContentPadding
import co.edu.konradlorenz.kapp.ui.navigation.KAppDestination
import co.edu.konradlorenz.kapp.ui.navigation.MainShell
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.KAppTheme
import co.edu.konradlorenz.kapp.ui.theme.Person
import co.edu.konradlorenz.kapp.ui.theme.toned
import coil3.compose.SubcomposeAsyncImage

private val CardShape = RoundedCornerShape(18.dp)
private val AvatarSize = 88.dp

/**
 * Perfil, from `GET /api/users/me` (issue #47).
 *
 * No mockup covers it, so it is built from Inicio's parts: the band, a card climbing 24 dp into it,
 * the K's colour for people. What is on it is what user 1.0.0 has - name, address, profile role
 * and, for a student, the academic block - and nothing it removed: no document, no phone, no
 * student code.
 *
 * Nothing on the card is editable but the picture, which is what the contract allows: names come
 * from Microsoft, the address from the Auth API and the academic block from SINU. The note under
 * the card says so, so the person knows where to change them.
 */
@Composable
fun ProfileScreen(viewModel: ProfileViewModel = viewModel(factory = ProfileViewModel.Factory)) {
    val state by viewModel.profile.collectAsState()
    var editing by rememberSaveable { mutableStateOf(false) }
    // The system's photo picker: no storage permission, and only images.
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        uri?.let(viewModel::onPicked)
    }
    ProfileContent(
        state = state,
        localPhoto = viewModel.localPhoto,
        avatarMessage = avatarMessage(viewModel.avatarError, viewModel.pickProblem),
        signingOut = viewModel.signingOut,
        onRetry = viewModel::retry,
        onEditAvatar = { editing = true },
        onSignOut = viewModel::signOut,
    )
    val profile = (state as? ProfileState.Ready)?.profile
    if (editing && profile != null) {
        AvatarSheet(
            hasLocalPhoto = viewModel.localPhoto != null,
            hasPhoto = viewModel.localPhoto != null || profile.avatarUrl != null,
            removing = viewModel.removingAvatar,
            onPick = {
                editing = false
                picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
            },
            onAdjust = {
                editing = false
                viewModel.adjust()
            },
            onRemove = {
                editing = false
                viewModel.removePhoto()
            },
            onDismiss = { editing = false },
        )
    }
    viewModel.adjusting?.let { picture ->
        AvatarAdjustDialog(picture, onSave = viewModel::saveCrop, onCancel = viewModel::cancelAdjust)
    }
}

@Composable
private fun ProfileContent(
    state: ProfileState,
    localPhoto: ImageBitmap?,
    @StringRes avatarMessage: Int?,
    signingOut: Boolean,
    onRetry: () -> Unit,
    onEditAvatar: () -> Unit,
    onSignOut: () -> Unit,
) {
    val scroll = rememberScrollState()
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        BrandBand(title = stringResource(R.string.home_shortcut_profile))

        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .padding(top = BandContentHeight - 24.dp)
                .verticalScroll(scroll)
                .padding(start = ScreenPadding, end = ScreenPadding, bottom = BarContentPadding)
                .navigationBarsPadding(),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .shadow(10.dp, CardShape, ambientColor = Brand, spotColor = Brand)
                    .clip(CardShape)
                    .background(MaterialTheme.colorScheme.surface)
                    .padding(horizontal = 20.dp, vertical = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                when (state) {
                    ProfileState.Loading -> CircularProgressIndicator(
                        modifier = Modifier.padding(vertical = 40.dp),
                        color = Brand.toned(),
                    )
                    ProfileState.Failed -> FailedCard(onRetry)
                    is ProfileState.Ready -> ProfileCard(
                        profile = state.profile,
                        localPhoto = localPhoto,
                        avatarMessage = avatarMessage,
                        onEditAvatar = onEditAvatar,
                    )
                }
            }

            if (state is ProfileState.Ready) {
                Text(
                    text = stringResource(
                        if (state.profile.academic != null) {
                            R.string.profile_where_from_student
                        } else {
                            R.string.profile_where_from
                        },
                    ),
                    modifier = Modifier.padding(horizontal = 4.dp, vertical = 12.dp),
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            } else {
                Spacer(Modifier.height(16.dp))
            }

            // Always there, even when the profile could not be read: signing out must never depend
            // on the server answering.
            // Pink like everything else that can be touched: grey read as unavailable.
            OutlinedButton(
                onClick = onSignOut,
                enabled = !signingOut,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = MaterialTheme.colorScheme.primary),
                border = BorderStroke(1.dp, MaterialTheme.colorScheme.primary),
            ) {
                Text(text = stringResource(R.string.sign_out), fontWeight = FontWeight.SemiBold)
            }
        }
        // Over the content, so what scrolls up goes under the title (BrandBand).
        BrandBand(
            title = stringResource(R.string.home_shortcut_profile),
            cover = true,
            scrolled = coverScrolled { scroll.value },
        )
    }
}

@Composable
private fun ProfileCard(
    profile: UserProfile,
    localPhoto: ImageBitmap?,
    @StringRes avatarMessage: Int?,
    onEditAvatar: () -> Unit,
) {
    Box {
        Avatar(profile, localPhoto)
        // The pencil: everything about the photo is behind it (AvatarSheet).
        Box(
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .size(32.dp)
                .clip(CircleShape)
                .background(MaterialTheme.colorScheme.primary)
                .border(2.dp, MaterialTheme.colorScheme.surface, CircleShape)
                .clickable(onClickLabel = stringResource(R.string.profile_edit_avatar), onClick = onEditAvatar),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                painter = painterResource(R.drawable.ic_pencil),
                contentDescription = stringResource(R.string.profile_edit_avatar),
                modifier = Modifier.size(16.dp),
                tint = MaterialTheme.colorScheme.onPrimary,
            )
        }
    }
    Spacer(Modifier.height(12.dp))
    Text(
        text = "${profile.firstName} ${profile.lastName}",
        style = MaterialTheme.typography.titleLarge,
        color = MaterialTheme.colorScheme.onSurface,
        textAlign = TextAlign.Center,
    )
    Spacer(Modifier.height(2.dp))
    Text(
        // A line may end after "@" or a dot, never in the middle of a word (#494); the invisible break
        // is not in what TalkBack reads or what is copied.
        text = profile.email.replace("@", "@\u200B").replace(".", ".\u200B"),
        modifier = Modifier.semantics { contentDescription = profile.email },
        fontSize = 14.sp,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        textAlign = TextAlign.Center,
    )
    roleLabel(profile.roles)?.let { label ->
        Spacer(Modifier.height(10.dp))
        Text(
            text = stringResource(label),
            modifier = Modifier
                .clip(RoundedCornerShape(50))
                .background(Person.toned().copy(alpha = 0.12f))
                .padding(horizontal = 12.dp, vertical = 4.dp),
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            color = Person.toned(),
        )
    }

    profile.academic?.let { academic ->
        Spacer(Modifier.height(20.dp))
        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
        AcademicRows(academic)
    }

    if (avatarMessage != null) {
        Spacer(Modifier.height(12.dp))
        Text(
            text = stringResource(avatarMessage),
            modifier = Modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite },
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.error,
            textAlign = TextAlign.Center,
        )
    }
}

/**
 * The photo picked on this phone first; then the account's picture when there is one and it
 * loads; the initials, as on Inicio, when there is neither. The mocks' picture lives on a host
 * that does not exist, so a debug build shows the initials until a photo is picked.
 */
@Composable
private fun Avatar(profile: UserProfile, localPhoto: ImageBitmap?) {
    if (localPhoto != null) {
        Image(
            bitmap = localPhoto,
            contentDescription = stringResource(R.string.profile_avatar_description),
            modifier = Modifier
                .size(AvatarSize)
                .clip(CircleShape),
            contentScale = ContentScale.Crop,
        )
        return
    }
    val initials = @Composable {
        Box(
            modifier = Modifier
                .size(AvatarSize)
                .clip(CircleShape)
                .background(Person.toned().copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = profile.toStudent().initials,
                fontSize = 30.sp,
                fontWeight = FontWeight.SemiBold,
                color = Person.toned(),
            )
        }
    }
    val url = profile.avatarUrl
    if (url == null) {
        initials()
    } else {
        SubcomposeAsyncImage(
            model = url,
            contentDescription = stringResource(R.string.profile_avatar_description),
            modifier = Modifier
                .size(AvatarSize)
                .clip(CircleShape),
            contentScale = ContentScale.Crop,
            loading = { initials() },
            error = { initials() },
        )
    }
}

/**
 * What the pencil opens: add or change the photo, adjust the one there is, or remove it. The
 * note says the truth about where it goes - user 1.0.0 has nowhere to upload a picture, so it
 * stays on this phone.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AvatarSheet(
    hasLocalPhoto: Boolean,
    hasPhoto: Boolean,
    removing: Boolean,
    onPick: () -> Unit,
    onAdjust: () -> Unit,
    onRemove: () -> Unit,
    onDismiss: () -> Unit,
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.padding(start = 8.dp, end = 8.dp, bottom = 24.dp)) {
            SheetAction(R.string.profile_avatar_pick, onClick = onPick)
            if (hasLocalPhoto) SheetAction(R.string.profile_avatar_adjust, onClick = onAdjust)
            if (hasPhoto) SheetAction(R.string.profile_remove_avatar, enabled = !removing, onClick = onRemove)
            Text(
                text = stringResource(R.string.profile_avatar_local_note),
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                fontSize = 13.sp,
                lineHeight = 18.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun SheetAction(@StringRes label: Int, enabled: Boolean = true, onClick: () -> Unit) {
    TextButton(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(12.dp),
    ) {
        Text(
            text = stringResource(label),
            modifier = Modifier.fillMaxWidth(),
            style = MaterialTheme.typography.bodyLarge,
        )
    }
}

/** The academic block, read from SINU: a student's only. */
@Composable
private fun AcademicRows(academic: AcademicInfo) {
    Column(modifier = Modifier.padding(top = 8.dp)) {
        InfoRow(R.string.profile_programme, academic.programName)
        InfoRow(R.string.profile_level, academic.currentLevel.toString())
        InfoRow(R.string.profile_pensum, academic.pensumCode)
    }
}

@Composable
private fun InfoRow(@StringRes label: Int, value: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = stringResource(label),
            fontSize = 14.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Spacer(Modifier.size(16.dp))
        Text(
            text = value,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.onSurface,
            textAlign = TextAlign.End,
        )
    }
}

@Composable
private fun FailedCard(onRetry: () -> Unit) {
    Text(
        text = stringResource(R.string.profile_failed),
        style = MaterialTheme.typography.titleMedium,
        color = MaterialTheme.colorScheme.onSurface,
        textAlign = TextAlign.Center,
    )
    Spacer(Modifier.height(12.dp))
    TextButton(onClick = onRetry) {
        Text(stringResource(R.string.profile_retry))
    }
}

/** The profile role in words. Permissions open the admin portal and are not shown here. */
@StringRes
internal fun roleLabel(roles: List<String>): Int? = when (ProfileRole.of(roles)) {
    ProfileRole.Student -> R.string.profile_role_student
    ProfileRole.Professor -> R.string.profile_role_professor
    ProfileRole.Staff -> R.string.profile_role_staff
    ProfileRole.Unassigned -> R.string.profile_role_unassigned
    // A visitor has no Perfil tab; the label is never asked for.
    ProfileRole.Guest, null -> null
}

private val PreviewStudent = UserProfile(
    id = "3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73",
    email = "pepito.perez@konradlorenz.edu.co",
    firstName = "Pepito",
    lastName = "Perez Gomez",
    avatarUrl = null,
    roles = listOf("ROLE_STUDENT"),
    active = true,
    academic = AcademicInfo(
        programCode = "506",
        programName = "Ingeniería de Sistemas",
        pensumCode = "1015",
        currentLevel = 8,
    ),
)

@Composable
private fun ProfilePreview(state: ProfileState) {
    KAppTheme {
        MainShell(current = KAppDestination.Profile, onSelect = {}) {
            ProfileContent(
                state = state,
                localPhoto = null,
                avatarMessage = null,
                signingOut = false,
                onRetry = {},
                onEditAvatar = {},
                onSignOut = {},
            )
        }
    }
}

@Preview(name = "Perfil · estudiante", showBackground = true, widthDp = 360, heightDp = 800)
@Composable
private fun ProfileStudentPreview() {
    ProfilePreview(ProfileState.Ready(PreviewStudent))
}

@Preview(name = "Perfil · sin conexión", showBackground = true, widthDp = 360, heightDp = 800)
@Composable
private fun ProfileFailedPreview() {
    ProfilePreview(ProfileState.Failed)
}

/** What Perfil says about the photo when it went wrong: what is wrong with the file, when that is known. */
@StringRes
fun avatarMessage(removalFailed: Boolean, pick: PictureProblem?): Int? = when {
    pick == PictureProblem.Damaged -> R.string.profile_avatar_damaged
    pick == PictureProblem.TooSmall -> R.string.profile_avatar_too_small
    pick != null || removalFailed -> R.string.profile_avatar_failed
    else -> null
}
