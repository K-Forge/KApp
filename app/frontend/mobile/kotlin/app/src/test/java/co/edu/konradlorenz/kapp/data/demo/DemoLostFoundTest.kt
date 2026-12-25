package co.edu.konradlorenz.kapp.data.demo

import co.edu.konradlorenz.kapp.data.lostfound.Page
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
import co.edu.konradlorenz.kapp.data.network.KAppApi
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The demo's list answers the filters and the cursor, so "Llaves" is not the whole list (#379). */
class DemoLostFoundTest {

    private val assets = File("src/demo/assets/demo/get/api/lost-and-found")
    private val first = File(assets, "items.json").readText()
    private val last = File(assets, "items.next.json").readText()

    private fun page(category: String? = null, building: String? = null, cursor: String? = null) =
        KAppApi.json.decodeFromString<Page<PublicItem>>(DemoLostFound.items(first, last, category, building, cursor))

    @Test
    fun `the list is the two example pages cut in pages of two`() {
        val one = page()
        assertEquals(listOf("KEYS", "BOTTLE"), one.items.map { it.categoryCode })
        val two = page(cursor = one.nextCursor)
        assertEquals(listOf("ELECTRONICS"), two.items.map { it.categoryCode })
        assertNull(two.nextCursor)
    }

    @Test
    fun `a category shows only its objects`() {
        val keys = page(category = "KEYS")
        assertEquals(listOf("KEYS"), keys.items.map { it.categoryCode })
        assertNull(keys.nextCursor)
    }

    @Test
    fun `a building shows only what was found there`() {
        assertEquals(listOf("BOTTLE"), page(building = "CPC1").items.map { it.categoryCode })
        assertEquals(listOf("ELECTRONICS"), page(building = "BI").items.map { it.categoryCode })
    }

    @Test
    fun `both filters together can leave nothing, which is a normal empty page`() {
        val none = page(category = "KEYS", building = "CPC1")
        assertEquals(emptyList<PublicItem>(), none.items)
        assertNull(none.nextCursor)
    }

    @Test
    fun `a cursor that means nothing starts at the beginning`() {
        assertEquals(listOf("KEYS", "BOTTLE"), page(cursor = "garbage").items.map { it.categoryCode })
    }
}
