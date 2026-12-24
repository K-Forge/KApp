package co.edu.konradlorenz.kapp.ui.map.search

import co.edu.konradlorenz.kapp.data.map.SpaceType
import co.edu.konradlorenz.kapp.ui.map.floor.MapStyle
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/** The shortcuts come out of the API's types and the shared style, never out of a name written in code. */
class SearchShortcutsTest {

    private val style = MapStyle.parse(File("src/main/assets/map-style.json").readText())

    private val catalogue = listOf(
        SpaceType("CLASSROOM", "Aula", "TEACHING"),
        SpaceType("RESTROOM", "Baño", "FACILITIES"),
        SpaceType("STAIRS", "Escalera", "CIRCULATION"),
        SpaceType("CAFETERIA", "Cafetería", "SOCIAL"),
        SpaceType("LIBRARY", "Biblioteca", "TEACHING"),
        SpaceType("LACTATION_ROOM", "Sala de lactancia", "FACILITIES"),
    )

    @Test
    fun `a shortcut is a type the style draws with an icon, by the API's name, what is needed on the way first`() {
        val shortcuts = shortcutsOf(catalogue, style) { true }
        assertEquals(
            listOf("RESTROOM" to "Baño", "LACTATION_ROOM" to "Sala de lactancia", "CAFETERIA" to "Cafetería", "LIBRARY" to "Biblioteca"),
            shortcuts.map { it.typeCode to it.name },
        )
        assertEquals("wc", shortcuts.first().iconName)
    }

    @Test
    fun `places to pass through are not shortcuts, and neither is a type with no icon in the app`() {
        assertEquals(emptyList<String>(), shortcutsOf(catalogue, style) { false }.map { it.typeCode })
        assertEquals(
            listOf("CAFETERIA"),
            shortcutsOf(catalogue, style) { it == "restaurant" }.map { it.typeCode },
        )
    }

    @Test
    fun `a type the portal adds and the style does not draw is not a shortcut`() {
        assertEquals(emptyList<String>(), shortcutsOf(listOf(SpaceType("NEW_THING", "Algo", "SOCIAL")), style) { true }.map { it.typeCode })
    }

    @Test
    fun `no catalogue, no shortcuts`() {
        assertEquals(emptyList<SearchShortcut>(), shortcutsOf(emptyList(), style) { true })
    }
}
