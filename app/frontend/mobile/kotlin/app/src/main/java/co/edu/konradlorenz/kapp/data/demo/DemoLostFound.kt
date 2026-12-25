package co.edu.konradlorenz.kapp.data.demo

import co.edu.konradlorenz.kapp.data.lostfound.Page
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
import co.edu.konradlorenz.kapp.data.network.KAppApi

/**
 * The demo's list of objects in storage (#379): the contract's two example pages joined, then
 * filtered and cut into pages the way the API does, so the filters and "Ver más" can be seen
 * without a server. The cursor here is only where the next page starts: the demo keeps no state,
 * and a real cursor is opaque to the app.
 */
object DemoLostFound {

    const val PAGE_SIZE = 2

    fun items(
        firstPage: String,
        lastPage: String,
        categoryCode: String?,
        buildingCode: String?,
        cursor: String?,
        limit: Int = PAGE_SIZE,
    ): String {
        val all = listOf(firstPage, lastPage).flatMap { KAppApi.json.decodeFromString<Page<PublicItem>>(it).items }
            .filter { categoryCode == null || it.categoryCode == categoryCode }
            .filter { buildingCode == null || it.place.buildingCode == buildingCode }
        val from = cursor?.removePrefix("demo-")?.toIntOrNull()?.coerceIn(0, all.size) ?: 0
        val to = (from + limit).coerceAtMost(all.size)
        val page = Page(all.subList(from, to), if (to < all.size) "demo-$to" else null)
        return KAppApi.json.encodeToString(page)
    }
}
