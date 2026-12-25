package co.edu.konradlorenz.kapp.data.schedule

/** The map's name for a room, only when SINU gave a code (it has a hyphen, like `P2-SALA-COMPUTO-1`) and the map has a name. */
fun mapRoomName(room: String, mapName: String?): String? =
    mapName?.trim()?.takeIf { it.isNotEmpty() && '-' in room && !it.equals(room, ignoreCase = true) }
