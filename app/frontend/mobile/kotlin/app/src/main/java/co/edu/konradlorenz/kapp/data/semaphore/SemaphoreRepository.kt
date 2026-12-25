package co.edu.konradlorenz.kapp.data.semaphore

import co.edu.konradlorenz.kapp.data.cache.OfflineCache
import co.edu.konradlorenz.kapp.data.network.KAppApi
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import retrofit2.HttpException
import java.io.IOException
import kotlin.coroutines.cancellation.CancellationException

/** Everything the semáforo is drawn from, read together. Serializable for OfflineCache. */
@Serializable
data class SemaphoreData(
    val semaphore: StudentSemaphore,
    val summary: ProgressSummary,
    val pensum: Pensum,
    /** `pensumItemCode`s of `GET /api/semaphore/me/eligible`. */
    val eligible: Set<String>,
    /** The primary one first, as the API sends them. */
    val plans: List<AcademicPlan>,
    /**
     * `false` when `GET /me/plans` failed while the rest was read: [plans] is then empty because it is
     * unknown, not because there are none. The semáforo is SINU's and does not depend on the plans, so
     * it stays; but no plan may be created on top of a list that was never read.
     */
    val plansRead: Boolean = true,
)

sealed interface SemaphoreState {
    data object Loading : SemaphoreState

    /** [offlineSince]: with no network, the copy OfflineCache saved then, not a fresh answer. */
    data class Ready(val data: SemaphoreData, val offlineSince: Long? = null) : SemaphoreState

    /** `404`: SINU has no program for this person. Not an error to retry. */
    data object NoProgram : SemaphoreState

    data object Failed : SemaphoreState
}

/** `GET /me` of the semáforo answered 404: SINU has no program for this person. */
private class NoProgramException : Exception()

/** How a plan write went. */
sealed interface WriteResult {
    data object Ok : WriteResult

    /** The server said no. Its own sentence is not shown: it is not written for a person. */
    data object Refused : WriteResult

    data object Offline : WriteResult
    data object Failed : WriteResult
}

/**
 * The student's semáforo and plans (docs/api/semaphore.openapi.yaml), read once and shared by
 * Inicio's semester card and the Semáforo tab. A student only: everybody else gets `403` here,
 * which is why neither screen asks for anybody else.
 *
 * **Plans are applied here, not taken from the answer.** A placement that the server accepted is
 * written into the plan already held, which is exactly what a real server answers - and against the
 * mocks, which store nothing and answer the same example to every write, it is the only way a move
 * shows up at all.
 */
class SemaphoreRepository(private val api: SemaphoreApi, private val offline: OfflineCache? = null) {

    private val loading = Mutex()
    private val current = MutableStateFlow<SemaphoreState>(SemaphoreState.Loading)
    private var bank: List<ElectiveOffering>? = null

    val state: StateFlow<SemaphoreState> = current.asStateFlow()

    /**
     * Reads it all, unless it is already here - a copy from [offline] is read again, in case the
     * network is back. Never throws, short of cancellation.
     */
    suspend fun load(): SemaphoreState = loading.withLock {
        current.value.takeIf { it is SemaphoreState.Ready && it.offlineSince == null && it.data.plansRead }?.let { return@withLock it }
        current.value = SemaphoreState.Loading
        current.value = try {
            SemaphoreState.Ready(read().also { save(it) })
        } catch (e: CancellationException) {
            throw e
        } catch (_: NoProgramException) {
            SemaphoreState.NoProgram
        } catch (_: HttpException) {
            // Only the semáforo's own 404 means "no program": a 404 from the pensum or eligible is a failure to retry.
            SemaphoreState.Failed
        } catch (_: IOException) {
            offline?.read(CACHE, SemaphoreData.serializer())
                ?.let { SemaphoreState.Ready(it.value, offlineSince = it.savedAt) }
                ?: SemaphoreState.Failed
        } catch (_: Exception) {
            SemaphoreState.Failed
        }
        current.value
    }

    /**
     * Keeps [data] as the offline copy. Plans that were not read must not replace the ones the copy
     * holds: with no network later the student would lose sight of them. So the copy's plans stay when
     * it is of the same pensum, and with another pensum nothing is saved.
     */
    private fun save(data: SemaphoreData) {
        val cache = offline ?: return
        if (data.plansRead) return cache.save(CACHE, SemaphoreData.serializer(), data)
        val kept = cache.read(CACHE, SemaphoreData.serializer())?.value
            ?.takeIf { it.pensum.pensumCode == data.pensum.pensumCode } ?: return
        cache.save(CACHE, SemaphoreData.serializer(), data.copy(plans = kept.plans, plansRead = true))
    }

    /**
     * Reads only the plans again, when they were not read: the semáforo stays as it is, never back to
     * Loading. `true` when the plans are known (they already were, or now are).
     */
    suspend fun rereadPlans(): Boolean = loading.withLock {
        val data = ready() ?: return@withLock false
        if (data.plansRead) return@withLock true
        val plans = attempt { api.myPlans() } ?: return@withLock false
        update { it.copy(plans = plans, plansRead = true) }
        true
    }

    /** The pensum code comes from the semáforo, so that one goes first and the rest together. */
    private suspend fun read(): SemaphoreData = coroutineScope {
        val semaphore = try {
            api.mySemaphore()
        } catch (e: HttpException) {
            if (e.code() == 404) throw NoProgramException() else throw e
        }
        val summary = async { api.mySummary() }
        val pensum = async { api.pensum(semaphore.pensumCode) }
        val eligible = async { api.myEligible() }
        // Only the plans may fail without taking the semáforo with them (a 404 here is not "no program").
        val plans = async { attempt { api.myPlans() } }
        SemaphoreData(
            semaphore = semaphore,
            summary = summary.await(),
            pensum = pensum.await(),
            eligible = eligible.await().mapTo(mutableSetOf()) { it.pensumItemCode },
            plans = plans.await().orEmpty(),
            plansRead = plans.await() != null,
        )
    }

    /** This semester's elective bank for the student's pensum, read once. `null` if it failed. */
    suspend fun electives(): List<ElectiveOffering>? {
        bank?.let { return it }
        val data = ready() ?: return null
        return attempt { api.electives(data.pensum.pensumCode) }?.also { bank = it }
    }

    /** Creates a plan, which starts empty. The new plan, or `null` if it was refused. */
    suspend fun createPlan(name: String): AcademicPlan? {
        val data = ready()?.takeIf { it.plansRead } ?: return null
        val created = attempt { api.createPlan(AcademicPlanRequest(name, data.pensum.pensumCode)) }
            ?: return null
        // As the request asked: a new plan has this name and no placements. The mocks answer a
        // fixed example, with the id of the plan already listed, which is why it replaces by id.
        val plan = created.copy(name = name, placements = emptyList())
        update { it.copy(plans = it.plans.filterNot { p -> p.id == plan.id } + plan) }
        return plan
    }

    suspend fun deletePlan(planId: String): Boolean {
        attempt { api.deletePlan(planId).also { if (!it.isSuccessful) throw HttpException(it) } }
            ?: return false
        update { it.copy(plans = it.plans.filterNot { p -> p.id == planId }) }
        return true
    }

    /**
     * Puts an item at [level] in a plan, with [elective] chosen when it is an elective slot.
     * Whether the bank offers that elective is read off the bank already loaded, if it is.
     */
    suspend fun place(planId: String, item: PensumCourse, level: Int, elective: String?): Boolean =
        placeResult(planId, item, level, elective) == WriteResult.Ok

    /** [place], saying why when it did not go through. */
    suspend fun placeResult(planId: String, item: PensumCourse, level: Int, elective: String?): WriteResult {
        val failure = writeFailure { api.place(planId, item.pensumItemCode, PlacementRequest(level, elective)) }
        if (failure != null) return failure
        val placement = Placement(
            pensumItemCode = item.pensumItemCode,
            plannedLevel = level,
            electiveSinuCode = elective,
            electiveOffered = elective?.let { code -> bank?.any { it.sinuCode == code } },
        )
        updatePlan(planId) { plan ->
            plan.copy(placements = plan.placements.filterNot { it.pensumItemCode == item.pensumItemCode } + placement)
        }
        return WriteResult.Ok
    }

    /** Takes an item back to its pensum level, and an elective slot back to no chosen course. */
    suspend fun reset(planId: String, item: PensumCourse): Boolean = resetResult(planId, item) == WriteResult.Ok

    suspend fun resetResult(planId: String, item: PensumCourse): WriteResult {
        val failure = writeFailure { api.resetPlacement(planId, item.pensumItemCode) }
        if (failure != null) return failure
        updatePlan(planId) { plan ->
            plan.copy(placements = plan.placements.filterNot { it.pensumItemCode == item.pensumItemCode })
        }
        return WriteResult.Ok
    }

    /** `null` when [call] went through; otherwise how it failed. */
    private suspend fun writeFailure(call: suspend () -> Any?): WriteResult? = try {
        call()
        null
    } catch (e: CancellationException) {
        throw e
    } catch (e: HttpException) {
        if (e.code() in 400..499) WriteResult.Refused else WriteResult.Failed
    } catch (_: IOException) {
        WriteResult.Offline
    } catch (_: Exception) {
        WriteResult.Failed
    }

    /** Forgets everything. Called when the session ends. */
    fun clear() {
        current.value = SemaphoreState.Loading
        bank = null
    }

    private fun ready(): SemaphoreData? = (current.value as? SemaphoreState.Ready)?.data

    /** Applies a change the server took, and keeps the offline copy in step with it. */
    private fun update(change: (SemaphoreData) -> SemaphoreData) {
        current.update { state ->
            if (state is SemaphoreState.Ready) state.copy(data = change(state.data)) else state
        }
        ready()?.let { save(it) }
    }

    companion object {
        private const val CACHE = "semaphore"
    }

    private fun updatePlan(planId: String, change: (AcademicPlan) -> AcademicPlan) = update { data ->
        data.copy(plans = data.plans.map { if (it.id == planId) change(it) else it })
    }

    /** [call]'s answer, or `null` when it failed for any reason but cancellation. */
    private suspend fun <T> attempt(call: suspend () -> T): T? = try {
        call()
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        null
    }
}
