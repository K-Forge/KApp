package co.edu.konradlorenz.kapp

import android.app.Application
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import co.edu.konradlorenz.kapp.data.auth.MicrosoftSignIn
import co.edu.konradlorenz.kapp.data.cache.OfflineCache
import co.edu.konradlorenz.kapp.data.crypto.AesGcmCipher
import co.edu.konradlorenz.kapp.data.demo.DemoBackend
import co.edu.konradlorenz.kapp.data.demo.DemoClock
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundRepository
import co.edu.konradlorenz.kapp.data.map.CampusSearch
import co.edu.konradlorenz.kapp.data.map.DirectionsLoader
import co.edu.konradlorenz.kapp.data.map.FloorRepository
import co.edu.konradlorenz.kapp.data.network.KAppApi
import co.edu.konradlorenz.kapp.data.network.NetworkStatus
import co.edu.konradlorenz.kapp.data.profile.LocalAvatar
import co.edu.konradlorenz.kapp.data.profile.MockProfilePreference
import co.edu.konradlorenz.kapp.data.profile.ProfileRepository
import co.edu.konradlorenz.kapp.data.profile.PictureResult
import co.edu.konradlorenz.kapp.data.profile.decodePicture
import co.edu.konradlorenz.kapp.data.schedule.RoomDirectionsLoader
import co.edu.konradlorenz.kapp.data.schedule.PreferencesScheduleViewStore
import co.edu.konradlorenz.kapp.data.schedule.ScheduleRepository
import co.edu.konradlorenz.kapp.data.schedule.ScheduleViewStore
import co.edu.konradlorenz.kapp.data.semaphore.SemaphoreRepository
import co.edu.konradlorenz.kapp.data.session.KeystoreSessionStore
import co.edu.konradlorenz.kapp.data.session.ProfileRole
import co.edu.konradlorenz.kapp.data.session.SessionManager
import co.edu.konradlorenz.kapp.data.visitor.VisitorPassRepository
import java.io.File
import java.time.LocalDate
import java.time.LocalTime
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking

/**
 * Holds the one instance of everything that must be shared: two clients sending different tokens,
 * or two session managers renewing the same refresh token, would undo each other.
 *
 * Built by hand rather than through a DI framework: there are a handful of objects, and a framework
 * would be more to read than they are.
 */
class AppContainer(context: Context) {

    /** The demo build answers every call from its assets (issue #159); every other build, nothing. */
    private val demo = if (BuildConfig.DEMO) DemoBackend(context.assets) else null

    /** What Inicio and Horario take as today and now: the device's, or the demo's fixed day. */
    val today: () -> LocalDate = if (BuildConfig.DEMO) { { DemoClock.today } } else LocalDate::now
    val now: () -> LocalTime = if (BuildConfig.DEMO) { { DemoClock.now } } else LocalTime::now

    /** The auth endpoints only. No token, no renewal - see AuthApi. */
    private val publicApi = KAppApi(accessToken = { null }, answerLocally = demo)

    val session = SessionManager(publicApi.auth, KeystoreSessionStore(context))

    /**
     * Everything else. It sends the session's token and renews it, blocking OkHttp's thread while
     * it does - which is what OkHttp's interceptors and authenticators are for.
     */
    val api = KAppApi(
        accessToken = { runBlocking { session.accessToken() } },
        renewAfterRejection = { rejected -> runBlocking { session.renewAfterRejection(rejected) } },
        answerLocally = demo,
    )

    /** Redeemed through the public client - the pass is the proof - and kept as a visitor session. */
    val visitorPasses = VisitorPassRepository(publicApi.auth, session)

    val microsoft = MicrosoftSignIn.forThisBuild(context)

    val network = NetworkStatus.of(context)

    /** Debug against the mocks only. See MockProfilePreference. */
    val mockProfile = MockProfilePreference(context)

    /** Inicio's last good answers, for when it opens with no network (#232), sealed like the session. */
    private val offline = OfflineCache(File(context.filesDir, "offline"), AesGcmCipher.keystore("kapp.offline"))

    val profile = ProfileRepository(
        users = api.users,
        session = session,
        prefer = { if (microsoft.isFake) "example=${mockProfile.example}" else null },
        offline = offline,
    )

    /** The profile photo picked on this phone, which the API has nowhere to upload yet. */
    val localAvatar = LocalAvatar(context)

    /** The view Horario was left on. */
    val scheduleView: ScheduleViewStore = PreferencesScheduleViewStore(context)

    /** Reads a picture the photo picker returned. */
    val decodePicture: (Uri) -> PictureResult = { decodePicture(context, it) }

    /** A student's only: the tab and Inicio's semester card ask for it, nobody else does. */
    val semaphore = SemaphoreRepository(api.semaphore, offline)

    /** The floors Mapa has read, by their ETag, for as long as the app runs. */
    val floors = FloorRepository(api.map)

    /** Mapa's search over the whole campus (#302). Nothing in it belongs to a person, so there is nothing to forget. */
    val campusSearch = CampusSearch(api.search, api.map)

    /** A student's or a professor's: staff have no timetable, and get 403. */
    val schedule = ScheduleRepository(api.schedule, api.map, offline)

    /** Where a class's room is, out of the answers the map already gives (#298). */
    val roomDirections = RoomDirectionsLoader(schedule, api.map, floors)

    /** Lost and found, for the three profile roles that may use it (#379). Nothing is kept: the screens hold what they show. */
    val lostFound = LostFoundRepository(api.lostFound)

    /**
     * The day Inicio last read, for the capsule beside the folded bar: only what was read, `null` until then.
     * Inicio publishes it and the bar reads it; nothing here is fetched for the bar.
     */
    val barDay = kotlinx.coroutines.flow.MutableStateFlow<co.edu.konradlorenz.kapp.ui.navigation.BarDay?>(null)

    /** The steps to a room, from what the map knows (#301). */
    val directions = DirectionsLoader(api.directions)

    init {
        // The profile follows the session: read when somebody is signed in - including a session
        // saved from an earlier run - and forgotten when the session ends, however it ends. The
        // semáforo and the timetable are read by the screens that show them, and forgotten with
        // the rest.
        MainScope().launch {
            session.session.map { it?.userId to it?.profileRole }.distinctUntilChanged().collect { (userId, role) ->
                if (userId == null) {
                    profile.clear()
                    semaphore.clear()
                    schedule.clear()
                    // Like the tabs (#239): the next person must not open on this one's data.
                    offline.clear()
                } else if (role != ProfileRole.Guest) {
                    // A visitor has no profile: /api/users/me would refuse the pass's token.
                    profile.load()
                }
            }
        }
    }

    /** KApp's session first - it is the one that matters - then Microsoft's account on the device. */
    suspend fun signOut() {
        session.signOut()
        microsoft.signOut()
    }
}

class KAppApplication : Application() {

    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        container = AppContainer(this)
    }
}
