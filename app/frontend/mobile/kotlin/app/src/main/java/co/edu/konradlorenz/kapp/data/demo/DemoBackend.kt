package co.edu.konradlorenz.kapp.data.demo

import android.content.res.AssetManager
import co.edu.konradlorenz.kapp.data.network.KAppApi
import co.edu.konradlorenz.kapp.data.semaphore.AcademicPlan
import co.edu.konradlorenz.kapp.data.semaphore.AcademicPlanRequest
import java.io.IOException
import java.time.Duration
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.UUID
import okhttp3.Interceptor
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import okio.Buffer

/**
 * The demo build's whole backend (issue #159): answers every API call from the contracts' examples
 * in src/demo/assets/demo, without opening a connection. The files are the Prism mocks' answers,
 * copied by scripts/capture-demo-data.sh, so the screens show what they show against the mocks.
 *
 * It keeps no state. Creating a plan or moving a course answers with the example plan, and the
 * next read shows the example again.
 */
class DemoBackend(private val assets: AssetManager) : Interceptor {

    /** The search, the catalogue of types and any room's detail, out of the same floors the demo draws (#302). */
    private val spaces = DemoSpaces(
        object : DemoFiles {
            override fun read(path: String) = try {
                assets.open("demo/$path").use { it.readBytes().decodeToString() }
            } catch (_: IOException) {
                null
            }

            override fun list(path: String) = assets.list("demo/$path")?.toList().orEmpty()
        },
    )

    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        // A new plan gets an id of its own and the name it was asked for, so the demo can hold
        // more than one plan and switch between them (issue #176). Everything else is a file.
        // A delivery code lasts 10 minutes from now, with the server's `Date`, as the real answer does:
        // a fixed date in the file would open every code already expired.
        if (request.method == "POST" && LOST_DELIVERY_CODE.matches(request.url.encodedPath.trim('/'))) {
            val now = Instant.now()
            return request.respond(
                201,
                """{"code":"6BTH4WNC","expiresAt":"${now.plus(Duration.ofMinutes(10))}"}""",
                "Date" to DateTimeFormatter.RFC_1123_DATE_TIME.format(now.atOffset(ZoneOffset.UTC)),
            )
        }
        if (request.method == "POST" && request.url.encodedPath.trim('/') == "api/semaphore/me/plans") {
            return request.respond(201, newPlan(Buffer().also { request.body?.writeTo(it) }.readUtf8()))
        }
        if (request.method == "GET") {
            val route = request.url.encodedPath.trim('/')
            if (route == "api/map/spaces/search") {
                val url = request.url
                return request.respond(
                    200,
                    spaces.search(
                        url.queryParameter("q"),
                        url.queryParameter("type"),
                        url.queryParameter("page")?.toIntOrNull() ?: 0,
                        url.queryParameter("size")?.toIntOrNull() ?: 20,
                    ),
                )
            }
            if (route == "api/map/space-types") return request.respond(200, spaces.types())
            if (route == "api/schedule/me/week") {
                // The same classes under the dates of the week asked for, not always those of the example.
                val example = assets.open("demo/get/api/schedule/me/week.json").use { it.readBytes().decodeToString() }
                DemoWeek.answer(example, request.url.queryParameter("date"))?.let { return request.respond(200, it) }
            }
            if (route == "api/lost-and-found/items") {
                val url = request.url
                return request.respond(
                    200,
                    DemoLostFound.items(
                        firstPage = assets.open("demo/get/api/lost-and-found/items.json").use { it.readBytes().decodeToString() },
                        lastPage = assets.open("demo/get/api/lost-and-found/items.next.json").use { it.readBytes().decodeToString() },
                        categoryCode = url.queryParameter("categoryCode"),
                        buildingCode = url.queryParameter("buildingCode"),
                        cursor = url.queryParameter("cursor"),
                    ),
                )
            }
        }
        val answer = if (request.method == "GET" && request.url.encodedPath.trim('/') == "api/map/directions") {
            DemoAnswer.Asset(
                directionsAsset(
                    request.url.queryParameter("toBuilding"),
                    request.url.queryParameter("to"),
                    request.url.queryParameter("stepFree") == "true",
                    request.url.queryParameter("fromBuilding"),
                ),
            )
        } else {
            answerFor(
                method = request.method,
                path = request.url.encodedPath,
                buildingCode = request.url.queryParameter("buildingCode"),
                prefer = request.header("Prefer"),
            )
        }
        return when (answer) {
            DemoAnswer.NoContent -> request.respond(204, "")
            is DemoAnswer.Asset -> try {
                request.respond(200, assets.open("demo/${answer.path}").use { it.readBytes().decodeToString() })
            } catch (_: IOException) {
                // A room the demo has no file for is still on a floor the demo draws (#302).
                val room = if (request.url.encodedPath.trim('/').startsWith("api/map/spaces/")) {
                    spaces.detail(request.url.queryParameter("buildingCode"), request.url.encodedPath.trim('/').substringAfterLast('/'))
                } else {
                    null
                }
                if (room != null) return request.respond(200, room)
                // The same body the services answer with, so a screen shows its "not found" state.
                request.respond(404, """{"status":404,"error":"Not Found","path":"${request.url.encodedPath}"}""")
            }
        }
    }

    companion object {
        /**
         * The file that answers a call, or that there is nothing to answer with. Pure, so the
         * mapping is unit-tested without Android.
         *
         * Files sit at `<method>/<path>.json`. Three calls do not map one to one:
         * - `/api/users/me` picks the profile from the `Prefer` header, as Prism does, so the
         *   picker on the login decides who signs in; a `PATCH` to it answers the same profile;
         * - `GET /api/map/spaces/{room}` is per building too, from the `buildingCode` query;
         * - a placement in a plan has ids in its path, and any ids answer with the example plan;
         * - lost and found keeps no state either: any object and any claim answer with the example's
         *   files (`any` in the path); the list of objects is filtered and paged in [DemoLostFound].
         */
        fun answerFor(method: String, path: String, buildingCode: String?, prefer: String?): DemoAnswer {
            val verb = method.lowercase()
            val route = path.trim('/')
            return when {
                route == "auth/logout" -> DemoAnswer.NoContent
                route == "api/users/me" ->
                    DemoAnswer.Asset("get/$route.${prefer?.substringAfter("example=", "")?.ifBlank { null } ?: "student"}.json")
                route.startsWith("api/map/spaces/") ->
                    DemoAnswer.Asset("get/api/map/spaces/$buildingCode-${route.substringAfterLast('/')}.json")
                route.startsWith("api/lost-and-found/") ->
                    DemoAnswer.Asset("$verb/${route.replace(LOST_ITEM_CLAIMS, "items/any/claims").replace(LOST_MY_CLAIM, "me/claims/any/$1")}.json")
                PLACEMENT.matches(route) -> DemoAnswer.Asset("put/api/semaphore/me/plans/any/placements/any.json")
                verb == "delete" -> DemoAnswer.NoContent
                else -> DemoAnswer.Asset("$verb/$route.json")
            }
        }

        /**
         * The file of a room's directions: one per building and room, and a second one with the stairs
         * left out for `stepFree=true`. A room with no file answers `404`, as the map does for one it does
         * not know.
         * From another building ([fromBuilding]) the answer carries the walk, which only one room has in the demo.
         */
        fun directionsAsset(toBuilding: String?, to: String?, stepFree: Boolean, fromBuilding: String? = null) =
            "get/api/map/directions/$toBuilding-$to${if (stepFree) ".stepfree" else if (fromBuilding != null) ".walk" else ""}.json"

        /**
         * The plan `POST /api/semaphore/me/plans` creates out of its request [body]: empty, named
         * as asked, with a fresh id.
         */
        fun newPlan(body: String): String {
            val asked = KAppApi.json.decodeFromString<AcademicPlanRequest>(body)
            val plan = AcademicPlan(
                id = "demo-${UUID.randomUUID()}",
                name = asked.name,
                pensumCode = asked.pensumCode,
                primary = false,
                placements = emptyList(),
            )
            return KAppApi.json.encodeToString(plan)
        }

        private val LOST_ITEM_CLAIMS = Regex("items/[^/]+/claims")
        private val LOST_DELIVERY_CODE = Regex("api/lost-and-found/me/claims/[^/]+/delivery-code")
        private val LOST_MY_CLAIM = Regex("me/claims/[^/]+/(cancel|delivery-code)")

        private val PLACEMENT = Regex("api/semaphore/me/plans/[^/]+/placements/[^/]+")

        private val JSON = "application/json".toMediaType()

        private fun Request.respond(code: Int, body: String, vararg headers: Pair<String, String>) = Response.Builder()
            .request(this)
            .protocol(Protocol.HTTP_1_1)
            .code(code)
            .message(if (code < 300) "OK" else "Not Found")
            .apply { headers.forEach { (name, value) -> header(name, value) } }
            .body(body.toResponseBody(JSON))
            .build()
    }
}

/** Where [DemoBackend] gets an answer from. */
sealed interface DemoAnswer {
    /** A file under src/demo/assets/demo. */
    data class Asset(val path: String) : DemoAnswer

    /** `204`, for what answers with no body: signing out and deleting a plan. */
    data object NoContent : DemoAnswer
}
