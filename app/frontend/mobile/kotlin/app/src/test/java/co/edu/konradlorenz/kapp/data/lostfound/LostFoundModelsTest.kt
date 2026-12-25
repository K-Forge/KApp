package co.edu.konradlorenz.kapp.data.lostfound

import co.edu.konradlorenz.kapp.data.network.KAppApi
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The contract's own examples, read by the models: the demo's files are those examples. */
class LostFoundModelsTest {

    private val assets = File("src/demo/assets/demo/")

    private inline fun <reified T> read(path: String): T =
        KAppApi.json.decodeFromString(File(assets, path).readText())

    @Test
    fun `the categories say which ones never take a photo`() {
        val categories = read<CategoryList>("get/api/lost-and-found/categories.json").items
        assertEquals(11, categories.size)
        assertEquals(listOf("DOCUMENT", "ID_CARD", "BANK_CARD"), categories.filter { !it.photoAllowed }.map { it.code })
    }

    @Test
    fun `the list shows the category, the place and the day`() {
        val page = read<Page<PublicItem>>("get/api/lost-and-found/items.json")
        assertEquals(2, page.items.size)
        assertEquals("Edificio Central", page.items[0].place.buildingName)
        assertNull(page.items[0].place.spaceCode)
        assertEquals("Cafetería", page.items[1].place.spaceName)
        assertEquals("2026-12-22", page.items[0].foundOn)
        assertTrue(page.nextCursor != null)
    }

    @Test
    fun `the last page has no cursor`() {
        assertNull(read<Page<PublicItem>>("get/api/lost-and-found/items.next.json").nextCursor)
    }

    @Test
    fun `a rejected claim has its status and nothing else`() {
        val claims = read<Page<MyClaim>>("get/api/lost-and-found/me/claims.json").items
        assertEquals(listOf(ClaimState.Confirmed, ClaimState.Rejected), claims.map { it.state })
        assertEquals(listOf(true, false), claims.map { it.state.open })
    }

    @Test
    fun `a delivery code is read and its expiry kept`() {
        val code = read<DeliveryCode>("post/api/lost-and-found/me/claims/any/delivery-code.json")
        assertEquals("6BTH4WNC", code.code)
        assertEquals("2026-12-23T17:15:00Z", code.expiresAt)
    }

    @Test
    fun `what I handed in says where it stands`() {
        val item = read<Page<HandedInItem>>("get/api/lost-and-found/me/handed-in.json").items.single()
        assertEquals(ItemState.InStorage, item.state)
    }

    @Test
    fun `a status added after this build is unknown, not an error`() {
        val item = KAppApi.json.decodeFromString<HandedInItem>(
            """{"id":"x","status":"DONATED","categoryCode":"NEW","categoryName":"Nuevo","place":{"buildingCode":"EC","buildingName":"Edificio Central","extra":1},"foundOn":"2026-12-22","handedInAt":"2026-12-22T19:41:07Z","photo":null}""",
        )
        assertEquals(ItemState.Unknown, item.state)
        assertEquals(ClaimState.Unknown, ClaimState.of("ESCALATED"))
        assertFalse(ClaimState.Unknown.open)
    }

    @Test
    fun `a request carries only what the contract names`() {
        val sent = KAppApi.json.encodeToString(HandInRequest("K7QM2XRP", "KEYS", "Llavero", PlaceRequest("EC"), "2026-12-22T14:35:00-05:00"))
        assertEquals(
            """{"handInCode":"K7QM2XRP","categoryCode":"KEYS","description":"Llavero","place":{"buildingCode":"EC","floorCode":null,"spaceCode":null},"foundAt":"2026-12-22T14:35:00-05:00"}""",
            sent,
        )
    }
}
