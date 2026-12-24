package co.edu.konradlorenz.kapp.ui.map.search

import co.edu.konradlorenz.kapp.data.map.SpaceType
import co.edu.konradlorenz.kapp.ui.map.floor.MapStyle

/** A shortcut over the search: one space type, by the name the API gives it, with the icon the map draws it with. */
data class SearchShortcut(val typeCode: String, val name: String, val iconName: String)

/**
 * The types people go looking for, out of the API's own catalogue: those the shared map style gives
 * an icon, without the stairs, lifts and entrances of `CIRCULATION`, which are somewhere to pass
 * through. What is needed on the way comes before where class is: services and social spaces
 * first, then the rest, each category keeping the catalogue's order. Nothing here names a place: a
 * type the portal adds and the style draws joins the shortcuts with no release. [hasIcon] says
 * whether this client has the drawable for the icon the style names.
 */
fun shortcutsOf(types: List<SpaceType>, style: MapStyle, hasIcon: (String) -> Boolean): List<SearchShortcut> =
    types
        .filter { it.category != CIRCULATION }
        .sortedBy { ON_THE_WAY.indexOf(it.category).let { rank -> if (rank < 0) ON_THE_WAY.size else rank } }
        .mapNotNull { type ->
            val icon = style.typeIcons[type.code]?.material?.takeIf(hasIcon) ?: return@mapNotNull null
            SearchShortcut(type.code, type.name, icon)
        }

private const val CIRCULATION = "CIRCULATION"

/** The categories people look for in passing, in the order they come first. The API's own closed list. */
private val ON_THE_WAY = listOf("FACILITIES", "SOCIAL", "PUBLIC_SERVICE")
