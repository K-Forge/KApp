package co.edu.konradlorenz.kapp.ui.directions

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.map.FloorPlan
import co.edu.konradlorenz.kapp.data.schedule.ClassRef
import co.edu.konradlorenz.kapp.data.schedule.RoomDirections
import co.edu.konradlorenz.kapp.data.schedule.RoomPlace
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.map.floor.FloorCanvas
import co.edu.konradlorenz.kapp.ui.map.floor.MapStyle
import co.edu.konradlorenz.kapp.ui.theme.tones

/**
 * "Cómo llegar" (#298): where a class's room is, from Inicio's card or Horario's sheet. A room
 * drawn on its floor opens that floor with the room selected and centred; a room the map knows but
 * has not drawn opens its floor under a card with the building, address, floor and wing, and
 * nothing highlighted. Every other case says what it is and shows what the timetable has - never
 * an empty map. Back returns to the screen the person came from.
 */
@Composable
fun RoomDirectionsScreen(
    ref: ClassRef,
    onBack: () -> Unit,
    viewModel: RoomDirectionsViewModel = viewModel(key = ref.toString(), factory = RoomDirectionsViewModel.factory(ref)),
) {
    BackHandler(onBack = onBack)
    val back = stringResource(R.string.directions_back)
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        BrandBand(
            title = stringResource(R.string.directions_title),
            leading = {
                TextButton(onClick = onBack, modifier = Modifier.semantics { contentDescription = back }) {
                    Text("‹", fontSize = 26.sp, color = Color.White)
                }
            },
        )
        when (val state = viewModel.state) {
            RoomDirections.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
            is RoomDirections.Placed -> OnFloor(state.place, state.plan, viewModel.style, placed = true, onRetry = viewModel::retry)
            is RoomDirections.Unplaced -> OnFloor(state.place, state.plan, viewModel.style, placed = false, onRetry = viewModel::retry)
            is RoomDirections.NotOnMap -> TimetableOnly(
                state.ref, R.string.directions_not_on_map_title, R.string.directions_not_on_map_body,
            )
            is RoomDirections.NoRoom -> TimetableOnly(
                state.ref, R.string.directions_no_room_title, R.string.directions_no_room_body,
            )
            is RoomDirections.NoBuilding -> TimetableOnly(
                state.ref, R.string.directions_no_building_title, R.string.directions_no_building_body,
            )
            is RoomDirections.Offline -> TimetableOnly(
                state.ref, R.string.directions_offline_title, R.string.directions_offline_body, onRetry = viewModel::retry,
            )
            is RoomDirections.Failed -> TimetableOnly(
                state.ref, R.string.directions_failed_title, R.string.directions_failed_body, onRetry = viewModel::retry,
            )
        }
    }
}

/**
 * The room's card over its floor. [placed] rooms are selected and centred on the plan; the others
 * say their exact place is not known, and the plan beside them has nothing highlighted.
 */
@Composable
private fun OnFloor(place: RoomPlace, plan: FloorPlan?, style: MapStyle, placed: Boolean, onRetry: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        PlaceCard(place, unplaced = !placed, modifier = Modifier.padding(horizontal = ScreenPadding, vertical = 12.dp))
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
                .navigationBarsPadding(),
            contentAlignment = Alignment.Center,
        ) {
            if (plan == null) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(stringResource(R.string.directions_floor_failed), color = MaterialTheme.colorScheme.onSurfaceVariant)
                    TextButton(onClick = onRetry) { Text(stringResource(R.string.map_retry)) }
                }
            } else {
                FloorCanvas(
                    plan,
                    style,
                    tones.dark,
                    Modifier.fillMaxSize().clipToBounds(),
                    selected = place.spaceCode.takeIf { placed },
                    focus = place.spaceCode.takeIf { placed },
                )
            }
        }
    }
}

/** The building, address, floor and wing of a room, and, when the plan cannot point at it, why not. */
@Composable
private fun PlaceCard(place: RoomPlace, unplaced: Boolean, modifier: Modifier = Modifier) {
    Card(
        modifier = modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite },
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
        elevation = CardDefaults.cardElevation(defaultElevation = 4.dp),
    ) {
        Column(Modifier.padding(16.dp)) {
            Text(
                // "Salón 405" only for a door that has a number; the internal code is never shown.
                text = place.doorCode?.let { stringResource(R.string.schedule_detail_room) + " " + it } ?: place.title,
                style = MaterialTheme.typography.titleLarge,
            )
            Detail(R.string.schedule_detail_building, place.buildingName)
            place.address?.let { Detail(R.string.directions_address, it) }
            Detail(R.string.schedule_detail_floor, place.floorName)
            place.wing?.let { Detail(R.string.directions_wing, it) }
            if (unplaced) {
                Text(
                    text = stringResource(R.string.directions_unplaced),
                    modifier = Modifier.padding(top = 10.dp),
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.Medium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }
        }
    }
}

/** A case with no room to point at: what it is, a retry when asking again may help, and the timetable's own words. */
@Composable
private fun TimetableOnly(
    ref: ClassRef,
    title: Int,
    body: Int,
    onRetry: (() -> Unit)? = null,
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .navigationBarsPadding()
            .padding(ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Card(
            modifier = Modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite },
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
            elevation = CardDefaults.cardElevation(defaultElevation = 4.dp),
        ) {
            Column(Modifier.padding(16.dp)) {
                Text(stringResource(title), style = MaterialTheme.typography.titleMedium)
                Text(
                    stringResource(body),
                    modifier = Modifier.padding(top = 4.dp),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                onRetry?.let {
                    TextButton(onClick = it, modifier = Modifier.padding(top = 4.dp)) { Text(stringResource(R.string.map_retry)) }
                }
            }
        }
        Card(
            modifier = Modifier.fillMaxWidth(),
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
        ) {
            Column(Modifier.padding(16.dp)) {
                Text(ref.courseName, style = MaterialTheme.typography.titleMedium)
                Detail(R.string.schedule_detail_time, "${ref.startTime} – ${ref.endTime}")
                Detail(R.string.schedule_detail_sede, ref.sede)
                ref.room?.let { Detail(R.string.schedule_detail_room, it) }
                Detail(R.string.schedule_detail_professor, ref.professor)
            }
        }
    }
}

@Composable
private fun Detail(label: Int, value: String) {
    Row(modifier = Modifier.padding(vertical = 3.dp)) {
        Text(
            text = stringResource(label),
            modifier = Modifier.width(96.dp),
            fontSize = 14.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(
            text = value,
            modifier = Modifier.weight(1f),
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.onSurface,
        )
    }
}
