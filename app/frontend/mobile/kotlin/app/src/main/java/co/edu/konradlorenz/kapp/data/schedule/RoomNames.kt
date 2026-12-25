package co.edu.konradlorenz.kapp.data.schedule

/** SINU wrote the room as a code (it has a hyphen, like `P2-SALA-COMPUTO-1`), not as the number on the door. */
fun isRoomCode(room: String): Boolean = '-' in room

/** The map's name for a room, only when SINU gave a code and the map has a name that differs from it. */
fun mapRoomName(room: String, mapName: String?): String? =
    mapName?.trim()?.takeIf { it.isNotEmpty() && isRoomCode(room) && !it.equals(room, ignoreCase = true) }
