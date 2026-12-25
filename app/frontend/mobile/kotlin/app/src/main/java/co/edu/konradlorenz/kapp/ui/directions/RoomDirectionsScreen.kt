package co.edu.konradlorenz.kapp.ui.directions

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Card
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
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
import co.edu.konradlorenz.kapp.data.schedule.SpaceRef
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
) = Directions(ref, onBack, viewModel)

/**
 * The same screen for a room a search found (#302): there is no class behind it, so the cases that
 * fall back on the timetable say only what the map could not.
 */
@Composable
fun SpaceDirectionsScreen(
    space: SpaceRef,
    onBack: () -> Unit,
    viewModel: RoomDirectionsViewModel = viewModel(key = space.toString(), factory = RoomDirectionsViewModel.factory(space)),
) = Directions(null, onBack, viewModel)

/** [ref] is the class this is for, when there is one: what the cases with no room to point at show. */
@Composable
private fun Directions(ref: ClassRef?, onBack: () -> Unit, viewModel: RoomDirectionsViewModel) {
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
            is RoomDirections.Placed -> OnFloor(state.place, state.plan, viewModel, placed = true)
            is RoomDirections.Unplaced -> OnFloor(state.place, state.plan, viewModel, placed = false)
            RoomDirections.NotOnMap -> Notice(
                ref, R.string.directions_not_on_map_title,
                if (ref != null) R.string.directions_not_on_map_body else R.string.directions_space_not_on_map_body,
            )
            RoomDirections.NoRoom -> Notice(ref, R.string.directions_no_room_title, R.string.directions_no_room_body)
            RoomDirections.NoBuilding -> Notice(ref, R.string.directions_no_building_title, R.string.directions_no_building_body)
            RoomDirections.Offline -> Notice(
                ref, R.string.directions_offline_title, R.string.directions_offline_body, onRetry = viewModel::retry,
            )
            RoomDirections.Failed -> Notice(
                ref, R.string.directions_failed_title, R.string.directions_failed_body, onRetry = viewModel::retry,
            )
        }
    }
}

/**
 * The room's card, and under it either the steps to get there or its floor. [placed] rooms are
 * selected and centred on the plan; the others say their exact place is not known, and the plan has
 * nothing highlighted. The steps open first: they are what the map always knows.
 */
@Composable
private fun OnFloor(place: RoomPlace, plan: FloorPlan?, viewModel: RoomDirectionsViewModel, placed: Boolean) {
    var showPlan by rememberSaveable { mutableStateOf(!viewModel.hasSteps) }
    val stepsOpen = viewModel.hasSteps && !showPlan
    // With the steps open the whole page scrolls, the card included: at large text the card alone fills half the screen.
    Column(if (stepsOpen) Modifier.fillMaxSize().verticalScroll(rememberScrollState()).navigationBarsPadding() else Modifier.fillMaxSize()) {
        if (viewModel.hasSteps) {
            // With the steps open, what is not known is said once, by the precision above them.
            PlaceCard(place, unplaced = !placed && !stepsOpen, modifier = Modifier.padding(horizontal = ScreenPadding, vertical = 12.dp))
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(horizontal = ScreenPadding)) {
                SegmentedButton(
                    selected = !showPlan,
                    onClick = { showPlan = false },
                    shape = SegmentedButtonDefaults.itemShape(0, 2),
                    modifier = Modifier.heightIn(min = 48.dp),
                ) { Text(stringResource(R.string.directions_tab_steps)) }
                SegmentedButton(
                    selected = showPlan,
                    onClick = { showPlan = true },
                    shape = SegmentedButtonDefaults.itemShape(1, 2),
                    modifier = Modifier.heightIn(min = 48.dp),
                ) { Text(stringResource(R.string.directions_tab_plan)) }
            }
        } else {
            PlaceCard(place, unplaced = !placed, modifier = Modifier.padding(horizontal = ScreenPadding, vertical = 12.dp))
        }
        if (stepsOpen) {
            DirectionsSteps(
                outcome = viewModel.steps,
                stepFree = viewModel.stepFree,
                onStepFree = viewModel::changeStepFree,
                onRetry = viewModel::retrySteps,
                wingName = place.wing,
                modifier = Modifier.padding(ScreenPadding),
            )
        } else {
            FloorPane(place, plan, viewModel.style, placed, viewModel::retry, Modifier.weight(1f))
        }
    }
}

@Composable
private fun FloorPane(place: RoomPlace, plan: FloorPlan?, style: MapStyle, placed: Boolean, onRetry: () -> Unit, modifier: Modifier) {
    Box(
        modifier = modifier
            .fillMaxWidth()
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
private fun Notice(
    ref: ClassRef?,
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
        if (ref != null) Card(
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
