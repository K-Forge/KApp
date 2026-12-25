package co.edu.konradlorenz.kapp.data.demo

import co.edu.konradlorenz.kapp.data.network.KAppApi
import co.edu.konradlorenz.kapp.data.semaphore.AcademicPlan
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * Which file answers which call in the demo build, and that the file is there: a call the demo
 * cannot answer is a screen that says "No pudimos cargar…" in the class delivery's screenshots.
 */
class DemoBackendTest {

    private fun answer(method: String, path: String, buildingCode: String? = null, prefer: String? = null, cursor: String? = null) =
        DemoBackend.answerFor(method, path, buildingCode, prefer, cursor)

    private fun asset(path: String) = DemoAnswer.Asset(path)

    @Test
    fun `a call maps to its method and path`() {
        assertEquals(asset("get/api/semaphore/me/summary.json"), answer("GET", "/api/semaphore/me/summary"))
        assertEquals(asset("post/auth/microsoft.json"), answer("POST", "/auth/microsoft"))
        assertEquals(asset("get/api/catalog/pensums/1015.json"), answer("GET", "/api/catalog/pensums/1015"))
    }

    @Test
    fun `the profile comes from the Prefer header, and a student when there is none`() {
        assertEquals(asset("get/api/users/me.professor.json"), answer("GET", "/api/users/me", prefer = "example=professor"))
        assertEquals(asset("get/api/users/me.staffAdmin.json"), answer("GET", "/api/users/me", prefer = "example=staffAdmin"))
        assertEquals(asset("get/api/users/me.unassigned.json"), answer("GET", "/api/users/me", prefer = "example=unassigned"))
        assertEquals(asset("get/api/users/me.student.json"), answer("GET", "/api/users/me"))
        assertEquals(asset("get/api/users/me.student.json"), answer("GET", "/api/users/me", prefer = "return=minimal"))
        assertEquals(asset("get/api/users/me.student.json"), answer("PATCH", "/api/users/me"))
    }

    @Test
    fun `a room is looked up with its building`() {
        assertEquals(asset("get/api/map/spaces/EC-405.json"), answer("GET", "/api/map/spaces/405", buildingCode = "EC"))
    }

    @Test
    fun `any plan and course answer with the example plan`() {
        val plan = asset("put/api/semaphore/me/plans/any/placements/any.json")
        assertEquals(plan, answer("PUT", "/api/semaphore/me/plans/66f0a1c2/placements/17070"))
        assertEquals(plan, answer("DELETE", "/api/semaphore/me/plans/abc/placements/59085"))
    }

    @Test
    fun `signing out and deleting a plan answer with no body`() {
        assertEquals(DemoAnswer.NoContent, answer("POST", "/auth/logout"))
        assertEquals(DemoAnswer.NoContent, answer("DELETE", "/api/semaphore/me/plans/66f0a1c2"))
    }

    @Test
    fun `every call the screens make has its file`() {
        // Gradle runs unit tests from the module's directory.
        val assets = File("src/demo/assets/demo")
        val calls = listOf(
            answer("POST", "/auth/microsoft"),
            answer("POST", "/auth/refresh"),
            answer("GET", "/api/users/me", prefer = "example=student"),
            answer("GET", "/api/users/me", prefer = "example=professor"),
            answer("GET", "/api/users/me", prefer = "example=staffAdmin"),
            answer("GET", "/api/semaphore/me"),
            answer("GET", "/api/semaphore/me/summary"),
            answer("GET", "/api/semaphore/me/eligible"),
            answer("GET", "/api/semaphore/me/plans"),
            answer("POST", "/api/semaphore/me/plans"),
            answer("GET", "/api/catalog/pensums/1015"),
            answer("GET", "/api/catalog/pensums/1015/electives"),
            answer("GET", "/api/schedule/me"),
            answer("GET", "/api/schedule/me/day"),
            answer("GET", "/api/schedule/me/week"),
            answer("GET", "/api/map/spaces/405", buildingCode = "EC"),
            answer("GET", "/api/map/buildings"),
            answer("PUT", "/api/semaphore/me/plans/x/placements/y"),
            answer("POST", "/auth/visitor-passes/KL-V-7K2M-QX9P/redeem"),
            answer("GET", "/api/lost-and-found/categories"),
            answer("GET", "/api/lost-and-found/items"),
            answer("GET", "/api/lost-and-found/items", cursor = "abc"),
            answer("GET", "/api/lost-and-found/me/claims"),
            answer("GET", "/api/lost-and-found/me/handed-in"),
            answer("POST", "/api/lost-and-found/items"),
            answer("POST", "/api/lost-and-found/items/4c7e2a90/claims"),
            answer("POST", "/api/lost-and-found/me/claims/b3e8a1d6/cancel"),
            answer("POST", "/api/lost-and-found/me/claims/b3e8a1d6/delivery-code"),
        )
        calls.filterIsInstance<DemoAnswer.Asset>().forEach {
            assertTrue("missing ${it.path}", File(assets, it.path).isFile)
        }
    }

    @Test
    fun `lost and found answers any object or claim with the example, and a cursor with the last page`() {
        assertEquals(asset("post/api/lost-and-found/items/any/claims.json"), answer("POST", "/api/lost-and-found/items/9d1b6e03/claims"))
        assertEquals(asset("post/api/lost-and-found/me/claims/any/cancel.json"), answer("POST", "/api/lost-and-found/me/claims/71c05e9a/cancel"))
        assertEquals(asset("post/api/lost-and-found/me/claims/any/delivery-code.json"), answer("POST", "/api/lost-and-found/me/claims/71c05e9a/delivery-code"))
        assertEquals(asset("get/api/lost-and-found/items.json"), answer("GET", "/api/lost-and-found/items"))
        assertEquals(asset("get/api/lost-and-found/items.next.json"), answer("GET", "/api/lost-and-found/items", cursor = "eyJ0Ijoi"))
        assertEquals(asset("post/api/lost-and-found/items.json"), answer("POST", "/api/lost-and-found/items"))
    }

    @Test
    fun `a new plan in the demo has its own id and the name asked for`() {
        val body = """{"name":"Plan B","pensumCode":"1015"}"""
        val first = KAppApi.json.decodeFromString<AcademicPlan>(DemoBackend.newPlan(body))
        val second = KAppApi.json.decodeFromString<AcademicPlan>(DemoBackend.newPlan(body))
        assertEquals("Plan B", first.name)
        assertEquals("1015", first.pensumCode)
        assertTrue(first.placements.isEmpty())
        assertTrue(first.id != second.id)
    }
}
