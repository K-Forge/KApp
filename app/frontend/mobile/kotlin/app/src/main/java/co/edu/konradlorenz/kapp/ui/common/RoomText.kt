package co.edu.konradlorenz.kapp.ui.common

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import co.edu.konradlorenz.kapp.R

/**
 * The one place that says a class's room, for Inicio, Horario and the TalkBack descriptions, so they
 * cannot drift apart. [roomName] is the map's name for a room SINU wrote as a code; without it the
 * door number is said as "Salón 405". [building] is added when the screen has the width for it.
 */
@Composable
fun roomText(room: String?, roomName: String?, building: String?): String = when {
    room == null -> stringResource(R.string.room_none)
    roomName != null && building != null -> stringResource(R.string.schedule_named_room_building, roomName, building)
    roomName != null -> roomName
    building != null -> stringResource(R.string.schedule_room_building, room, building)
    else -> stringResource(R.string.room_number, room)
}
