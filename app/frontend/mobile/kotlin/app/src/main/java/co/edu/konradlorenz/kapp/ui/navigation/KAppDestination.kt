package co.edu.konradlorenz.kapp.ui.navigation

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.ui.graphics.Color
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.session.ProfileRole
import co.edu.konradlorenz.kapp.data.session.Session
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.Passed
import co.edu.konradlorenz.kapp.ui.theme.Person
import co.edu.konradlorenz.kapp.ui.theme.Subject

/**
 * The five screens behind the floating bar.
 *
 * Declared in the order docs/design/mobile/HomeAndroid.dc.html draws them, which is the order the
 * bar iterates: Inicio in the middle, not at the left edge. The shortcuts on Inicio use the same
 * four entries in the order that card draws them instead.
 *
 * [colour] is the colour of the K each destination answers to. It is not decoration: it is what
 * tells the four apart on the shortcut tiles, where the icon is the only thing distinguishing
 * them. Pink is absent on purpose - it means "you can touch this" and nothing else, which is why
 * the active tab is the one thing in the bar that is pink.
 */
enum class KAppDestination(
    val route: String,
    @param:DrawableRes val icon: Int,
    @param:StringRes val label: Int,
    val colour: Color,
) {
    Profile("profile", R.drawable.ic_person, R.string.home_shortcut_profile, Person),
    Semaphore("semaphore", R.drawable.ic_semaphore, R.string.home_shortcut_semaphore, Passed),
    Home("home", R.drawable.ic_home, R.string.home_tab_home, Brand),
    Map("map", R.drawable.ic_pin, R.string.home_shortcut_map, Brand),
    Schedule("schedule", R.drawable.ic_calendar, R.string.home_shortcut_schedule, Subject),
}

/**
 * The tabs a profile role sees, in bar order. The table is issue #46's:
 *
 * | Profile role | Semaforo | Horario | Mapa |
 * |---|---|---|---|
 * | student | yes | yes | yes |
 * | professor | no | yes (the sections they teach) | yes |
 * | staff | no | no | yes |
 * | unassigned (#249) | no | no | yes |
 *
 * Inicio and Perfil are everybody's with a university account. With no profile role at all - a
 * role this build does not know yet - the safe answer is the tabs every role shares, rather than a
 * student's screens full of calls that would be refused.
 *
 * A visitor (`ROLE_GUEST`) gets the map and nothing else: the pass's token opens nothing more, and
 * there is no profile behind it to greet or show (#232).
 */
fun destinationsFor(role: ProfileRole?): List<KAppDestination> {
    val hidden = when (role) {
        ProfileRole.Guest -> return listOf(KAppDestination.Map)
        ProfileRole.Student -> emptySet()
        ProfileRole.Professor -> setOf(KAppDestination.Semaphore)
        ProfileRole.Staff, ProfileRole.Unassigned, null -> setOf(KAppDestination.Semaphore, KAppDestination.Schedule)
    }
    return KAppDestination.entries.filterNot { it in hidden }
}

/**
 * The screen the app opens on: none - the login - with no session, the map for a visitor, whose
 * pass opens nothing else, and Inicio for everybody with a university account.
 */
fun firstScreenFor(session: Session?): KAppDestination? = when {
    session == null -> null
    session.profileRole == ProfileRole.Guest -> KAppDestination.Map
    else -> KAppDestination.Home
}
