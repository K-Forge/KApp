package co.edu.konradlorenz.kapp.data.demo

import co.edu.konradlorenz.kapp.data.map.SearchOutcome
import co.edu.konradlorenz.kapp.data.map.SpacePage
import co.edu.konradlorenz.kapp.data.map.SpaceType
import co.edu.konradlorenz.kapp.data.network.KAppApi
import co.edu.konradlorenz.kapp.data.schedule.SpaceDetail
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The demo has no network, so its search answers from the floors it carries (#302): real spaces,
 * found by whole words as the API documents, and every one of them opens.
 */
class DemoSpacesTest {

    private val root = File("src/demo/assets/demo")

    private val demo = DemoSpaces(
        object : DemoFiles {
            override fun read(path: String) = File(root, path).takeIf { it.isFile }?.readText()
            override fun list(path: String) = File(root, path).list()?.toList().orEmpty()
        },
    )

    private fun search(query: String?, type: String? = null, page: Int = 0, size: Int = 20): SpacePage =
        KAppApi.json.decodeFromString(demo.search(query, type, page, size))

    @Test
    fun `a door number finds its room, and its own code comes first`() {
        val found = search("405")
        assertTrue(found.content.isNotEmpty())
        assertEquals("405", found.content.first().doorCode)
        assertEquals("EC", found.content.first().buildingCode)
    }

    @Test
    fun `it ignores case and accents`() {
        assertTrue(search("CAFETERIA").content.any { it.typeCode == "CAFETERIA" })
        assertEquals(search("cafetería").totalElements, search("CAFETERIA").totalElements)
    }

    @Test
    fun `it matches whole words, not prefixes`() {
        assertTrue(search("cafeteria").totalElements > 0)
        assertEquals(0, search("cafet").totalElements)
    }

    @Test
    fun `every word of the query has to be there`() {
        assertEquals(0, search("cafeteria biblioteca").totalElements)
        assertTrue(search("aula 405").content.all { it.name?.contains("405") == true })
    }

    @Test
    fun `a type lists every space of it and nothing else`() {
        val restrooms = search(null, "RESTROOM", size = 100)
        assertTrue(restrooms.totalElements > 0)
        assertTrue(restrooms.content.all { it.typeCode == "RESTROOM" })
    }

    @Test
    fun `pages go from the first to the last without repeating a space`() {
        val first = search(null, size = 20)
        val second = search(null, page = 1, size = 20)
        assertEquals(20, first.content.size)
        assertTrue(first.totalElements > 40)
        assertFalse(first.last)
        assertTrue(first.content.none { a -> second.content.any { it.code == a.code && it.buildingCode == a.buildingCode } })
        val lastPage = (first.totalElements - 1) / 20
        assertTrue(search(null, page = lastPage).last)
        assertTrue(search(null, page = lastPage + 1).content.isEmpty())
    }

    @Test
    fun `some of what it finds is not on the plan, and says so by having no shape`() {
        val all = search(null, "CLASSROOM", size = 100)
        assertTrue(all.content.any { !it.placed })
        assertTrue(search(null, "CAFETERIA").content.any { it.placed })
    }

    @Test
    fun `the catalogue has the types the floors use, by their names`() {
        val types: List<SpaceType> = KAppApi.json.decodeFromString(demo.types())
        assertEquals("Baño", types.first { it.code == "RESTROOM" }.name)
        assertEquals(types.map { it.code }.distinct(), types.map { it.code })
        assertTrue(types.any { it.code == "LIBRARY" })
    }

    @Test
    fun `every space it can find opens, on its own floor and in its own building`() {
        search(null, size = 100).content.forEach { hit ->
            val text = demo.detail(hit.buildingCode, hit.code)
            assertNotNull("${hit.buildingCode} ${hit.code} does not open", text)
            val detail: SpaceDetail = KAppApi.json.decodeFromString(text!!)
            assertEquals(hit.buildingCode, detail.building.code)
            assertEquals(hit.floorCode, detail.floor.code)
            assertEquals(hit.placed, detail.placed)
        }
    }

    @Test
    fun `a room that does not exist does not open`() {
        assertNull(demo.detail("EC", "NO-SUCH-ROOM"))
        assertNull(demo.detail("ZZ", "405"))
    }

    @Test
    fun `an empty answer is still an answer`() {
        val none = search("zzzzzz")
        assertEquals(0, none.totalElements)
        assertTrue(none.last)
        assertTrue(SearchOutcome.Found(emptyList(), 0, 0, false).results.isEmpty())
    }
}
