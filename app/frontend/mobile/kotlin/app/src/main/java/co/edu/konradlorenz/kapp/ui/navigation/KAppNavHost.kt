package co.edu.konradlorenz.kapp.ui.navigation

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.toRoute
import co.edu.konradlorenz.kapp.AppContainer
import co.edu.konradlorenz.kapp.data.lostfound.canUseLostAndFound
import co.edu.konradlorenz.kapp.data.schedule.ClassRef
import co.edu.konradlorenz.kapp.data.schedule.SpaceRef
import co.edu.konradlorenz.kapp.data.session.ProfileRole
import co.edu.konradlorenz.kapp.ui.directions.RoomDirectionsScreen
import co.edu.konradlorenz.kapp.ui.directions.SpaceDirectionsScreen
import co.edu.konradlorenz.kapp.ui.home.HomeScreen
import co.edu.konradlorenz.kapp.ui.invitation.InvitationScreen
import co.edu.konradlorenz.kapp.ui.login.LoginScreen
import co.edu.konradlorenz.kapp.ui.lostfound.LostFoundScreen
import co.edu.konradlorenz.kapp.ui.map.MapScreen
import co.edu.konradlorenz.kapp.ui.profile.ProfileScreen
import co.edu.konradlorenz.kapp.ui.schedule.ScheduleScreen
import co.edu.konradlorenz.kapp.ui.semaphore.SemaphoreScreen
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// The two routes outside the bar. The other five are in KAppDestination, which is also what the
// bar iterates, so a destination cannot be added to one and forgotten in the other.
private const val LOGIN = "login"
private const val INVITATION = "invitation"
private const val LOST_AND_FOUND = "lost-and-found"

/**
 * Every screen, and the one rule that crosses them: **no session, no tabs.**
 *
 * A saved session opens straight on Inicio, which is the point of keeping it - somebody who uses
 * the app at least once a month never sees the login again. When the session ends, whether by
 * signing out or because a renewal was refused, whatever is on screen gives way to the login.
 */
@Composable
fun KAppNavHost(container: AppContainer) {
    val navController = rememberNavController()
    val session by container.session.session.collectAsState()
    val destinations = destinationsFor(session?.profileRole)

    // Decided once: afterwards the session moves the screens, not the start destination. A visitor
    // has no Inicio: their pass opens on the map.
    val start = remember { firstScreenFor(session)?.route ?: LOGIN }
    val scope = rememberCoroutineScope()

    // A visitor pass does not renew: when its token runs out the session ends, and the effect below
    // takes the visitor back to the login, whether or not the map was asking for anything (#232).
    val visitorExpiresAt = session?.visitorPassEndsAt
    LaunchedEffect(visitorExpiresAt) {
        if (visitorExpiresAt == null) return@LaunchedEffect
        delay((visitorExpiresAt - System.currentTimeMillis()).coerceAtLeast(0))
        container.session.endIfExpired()
    }

    val signedIn = session != null
    LaunchedEffect(signedIn) {
        val route = navController.currentDestination?.route
        if (!signedIn && route != null && route != LOGIN && route != INVITATION) {
            navController.navigate(LOGIN) {
                popUpTo(navController.graph.id) { inclusive = true }
            }
            // openTab saves each tab it leaves, ViewModel included, and popping to the login does
            // not drop those. Without this, the next person to sign in on the phone opens Horario
            // and gets the previous one's week, restored without a single request.
            KAppDestination.entries.forEach { navController.clearBackStack(it.route) }
        }
    }

    // The capsule of the folded bar: the day Inicio read, at the time it is now (worked out again each minute).
    val barDay by container.barDay.collectAsState()
    val barNow by produceState(container.now()) {
        while (true) {
            value = container.now()
            delay(30_000)
        }
    }
    LaunchedEffect(signedIn) { if (!signedIn) container.barDay.value = null }
    val barContext = barContext(barDay, container.today(), barNow, hasMap = KAppDestination.Map in destinations)

    NavHost(navController = navController, startDestination = start) {
        composable(LOGIN) {
            LoginScreen(
                onSignIn = {
                    // Nobody goes back to the login with the back button once they are in.
                    navController.navigate(KAppDestination.Home.route) {
                        popUpTo(LOGIN) { inclusive = true }
                    }
                },
                onUseInvitationCode = { navController.navigate(INVITATION) },
            )
        }

        composable(INVITATION) {
            InvitationScreen(
                onBack = { navController.popBackStack() },
                // The pass is now a visitor session: straight to the map, with nothing to go back to.
                onRedeemed = {
                    navController.navigate(KAppDestination.Map.route) {
                        popUpTo(navController.graph.id) { inclusive = true }
                    }
                },
            )
        }

        // "Cómo llegar" (#298): where a class's room is. Outside the bar, like the login, and
        // pushed onto the tab it was opened from, so Back returns to that tab as it was left.
        composable<ClassRef> { entry ->
            RoomDirectionsScreen(ref = entry.toRoute<ClassRef>(), onBack = { navController.popBackStack() })
        }

        // The same screen for a room Mapa's search found (#302): no class behind it.
        composable<SpaceRef> { entry ->
            SpaceDirectionsScreen(space = entry.toRoute<SpaceRef>(), onBack = { navController.popBackStack() })
        }

        // Lost and found (#379): outside the bar, pushed from Inicio, with a way back. Inicio only
        // offers the way in to the roles the service admits; signing out leaves it like any screen.
        composable(LOST_AND_FOUND) {
            LostFoundScreen(onBack = { navController.popBackStack() })
        }

        // The tabs, each inside the shell that draws the bar over it.
        KAppDestination.entries.forEach { destination ->
            composable(destination.route) {
                MainShell(
                    current = destination,
                    destinations = destinations,
                    onSelect = { navController.openTab(it) },
                    context = barContext,
                    onContext = { context ->
                        when (context) {
                            is BarContext.Lesson -> navController.navigate(context.ref)
                            BarContext.FindRoom -> navController.openTab(KAppDestination.Map)
                        }
                    },
                ) {
                    when (destination) {
                        KAppDestination.Home -> HomeScreen(
                            destinations = destinations,
                            noRole = session?.profileRole == ProfileRole.Unassigned,
                            staff = session?.profileRole == ProfileRole.Staff,
                            onOpen = { navController.openTab(it) },
                            onDirections = { navController.navigate(it) },
                            onLostAndFound = if (canUseLostAndFound(session?.profileRole)) {
                                { navController.navigate(LOST_AND_FOUND) }
                            } else {
                                null
                            },
                        )
                        KAppDestination.Profile -> ProfileScreen()
                        KAppDestination.Semaphore -> SemaphoreScreen()
                        KAppDestination.Schedule -> ScheduleScreen(onDirections = { navController.navigate(it) })
                        KAppDestination.Map -> MapScreen(
                            onOpenSpace = { navController.navigate(it) },
                            onExit = if (session?.profileRole == ProfileRole.Guest) {
                                { scope.launch { container.session.signOut() } }
                            } else {
                                null
                            },
                            visitorPassEndsAt = session?.takeIf { it.profileRole == ProfileRole.Guest }?.visitorPassEndsAt,
                        )
                    }
                }
            }
        }
    }
}

/**
 * Moves to one of the tabs.
 *
 * The tabs sit side by side rather than stacking: every move pops back to Inicio first, so the bar
 * never builds a history of itself and Back from any tab leaves for Inicio rather than retracing
 * which ones were visited. `saveState` and `restoreState` keep what a tab had on it - a scroll
 * position, later a loaded list - so returning to one is not a reload. They are kept only for the
 * session: signing out clears them.
 *
 * Tapping the tab you are already on lands on the same destination and `launchSingleTop` keeps it
 * rather than putting a second copy on the stack.
 */
private fun NavHostController.openTab(destination: KAppDestination) {
    navigate(destination.route) {
        popUpTo(KAppDestination.Home.route) { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}
