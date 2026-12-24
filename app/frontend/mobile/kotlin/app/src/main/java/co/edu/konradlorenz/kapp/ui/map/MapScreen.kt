package co.edu.konradlorenz.kapp.ui.map

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.map.Building
import co.edu.konradlorenz.kapp.data.schedule.SpaceRef
import co.edu.konradlorenz.kapp.ui.common.BandContentHeight
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.common.BandOverlap
import co.edu.konradlorenz.kapp.ui.map.search.SearchHeader
import co.edu.konradlorenz.kapp.ui.map.search.SearchState
import co.edu.konradlorenz.kapp.ui.map.search.searchItems
import co.edu.konradlorenz.kapp.ui.navigation.BarContentPadding
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.toned

/**
 * Mapa: the campus's buildings with the code a class's room carries in Horario, and, once one is
 * tapped, its floors (FloorScreen). Everything on it comes from the map API; nothing is drawn by
 * hand.
 *
 * [onExit] is a visitor's way out (#232): the map is all they have, so "Salir" sits on its band.
 * It asks first, because a pass works once: whoever leaves needs a new code from reception.
 * [visitorPassEndsAt] is when the visitor's pass ends, said at the top in place of Horario, which a
 * visitor does not have.
 */
@Composable
fun MapScreen(
    onOpenSpace: (SpaceRef) -> Unit,
    onExit: (() -> Unit)? = null,
    visitorPassEndsAt: Long? = null,
    viewModel: MapViewModel = viewModel(factory = MapViewModel.Factory),
) {
    val opened = viewModel.opened
    if (opened != null) {
        FloorScreen(
            opened = opened,
            style = viewModel.style,
            onFloor = { viewModel.showFloor(opened.building, it) },
            onBack = viewModel::close,
        )
        return
    }
    val list = rememberLazyListState()
    var confirmExit by rememberSaveable { mutableStateOf(false) }
    val search = viewModel.search
    val searching = search.state != SearchState.Idle
    val focus = LocalFocusManager.current
    // Back puts the search away before it leaves the map; scrolling the results puts the keyboard away.
    BackHandler(enabled = searching || search.query.isNotEmpty()) { focus.clearFocus(); search.clear() }
    LaunchedEffect(list.isScrollInProgress) { if (list.isScrollInProgress) focus.clearFocus() }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        BrandBand(title = stringResource(R.string.home_shortcut_map))
        // The search card climbs 24 dp back into the band, as the cards on the other tabs do. It
        // stays put: it is what the person is typing in, so only what is under it scrolls.
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(top = BandContentHeight - BandOverlap),
        ) {
            SearchHeader(search, modifier = Modifier.padding(horizontal = ScreenPadding))
            LazyColumn(
                state = list,
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(
                    start = ScreenPadding,
                    end = ScreenPadding,
                    top = 12.dp,
                    bottom = BarContentPadding,
                ),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (searching) {
                    searchItems(search, viewModel.style) { onOpenSpace(SpaceRef(it.buildingCode, it.code)) }
                } else {
                    item { ComingNext(visitorPassEndsAt) }
                    when (val state = viewModel.state) {
                        BuildingsState.Loading -> item {
                            Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                                CircularProgressIndicator()
                            }
                        }
                        BuildingsState.Failed -> item {
                            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(stringResource(R.string.map_failed), color = MaterialTheme.colorScheme.onSurfaceVariant)
                                TextButton(onClick = viewModel::retry) { Text(stringResource(R.string.map_retry)) }
                            }
                        }
                        is BuildingsState.Ready -> items(state.buildings, key = { it.code }) {
                            BuildingRow(it, onClick = { viewModel.open(it) })
                        }
                    }
                }
            }
        }
        // Over the content, so what scrolls up goes under the title (BrandBand).
        BrandBand(
            title = stringResource(R.string.home_shortcut_map),
            cover = true,
            // Nothing scrolls under the band: the search card is fixed beneath it.
            scrolled = 0.dp,
            trailing = onExit?.let {
                {
                    TextButton(onClick = { confirmExit = true }) {
                        Text(stringResource(R.string.map_visitor_exit), color = Color.White, fontWeight = FontWeight.SemiBold)
                    }
                }
            },
        )
    }
    if (confirmExit && onExit != null) {
        AlertDialog(
            onDismissRequest = { confirmExit = false },
            title = { Text(stringResource(R.string.map_visitor_exit_title)) },
            text = { Text(stringResource(R.string.map_visitor_exit_body)) },
            confirmButton = {
                TextButton(onClick = { confirmExit = false; onExit() }) {
                    Text(stringResource(R.string.map_visitor_exit))
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmExit = false }) {
                    Text(stringResource(R.string.map_visitor_exit_cancel))
                }
            },
        )
    }
}

/** What Mapa does, said plainly, at the top; for a visitor, with when their pass ends. */
@Composable
private fun ComingNext(visitorPassEndsAt: Long?) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(10.dp, CardShape, ambientColor = Brand, spotColor = Brand)
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(horizontal = 20.dp, vertical = 22.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            modifier = Modifier
                .size(48.dp)
                .clip(CircleShape)
                .background(Brand.toned().copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(R.drawable.ic_pin), contentDescription = null, tint = Brand.toned(), modifier = Modifier.size(24.dp))
        }
        Spacer(Modifier.height(10.dp))
        Text(
            stringResource(R.string.map_next_title),
            style = MaterialTheme.typography.titleMedium,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(6.dp))
        val end = visitorPassEndsAt?.let { visitorPassEnd(it, System.currentTimeMillis()) }
        Text(
            when {
                end == null -> stringResource(R.string.map_next_body)
                end.tomorrow -> stringResource(R.string.map_visitor_body_tomorrow, end.time)
                else -> stringResource(R.string.map_visitor_body_today, end.time)
            },
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
    }
}

/**
 * One building: its code in a badge, its name, its address when there is one, and its levels.
 * Tapping it opens its floors.
 */
@Composable
private fun BuildingRow(building: Building, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RowShape)
            .clickable(onClick = onClick)
            .background(MaterialTheme.colorScheme.surface)
            .padding(14.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                // One width for every code, up to JAAB's four letters, so the names line up.
                .width(64.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Brand.toned().copy(alpha = 0.12f))
                .padding(vertical = 10.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(building.code, color = Brand.toned(), fontWeight = FontWeight.Bold)
        }
        Column(Modifier.weight(1f)) {
            Text(building.name, style = MaterialTheme.typography.titleSmall)
            building.address?.let {
                Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Text(
                pluralStringResource(R.plurals.map_levels, building.floors.size, building.floors.size),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

private val CardShape = RoundedCornerShape(18.dp)
private val RowShape = RoundedCornerShape(14.dp)
