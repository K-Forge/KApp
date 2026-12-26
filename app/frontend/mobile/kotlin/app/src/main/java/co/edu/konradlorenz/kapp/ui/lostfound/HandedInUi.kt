package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.lostfound.HandedInItem
import co.edu.konradlorenz.kapp.data.lostfound.ItemState
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.foundOnText
import co.edu.konradlorenz.kapp.data.lostfound.text
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.toned

private val CardShape = RoundedCornerShape(16.dp)

/**
 * Entregados: what I handed in and where each stands. Only the category, the place and the day, never
 * what anybody wrote about the object. Empty is only a `200` with nothing; a read that failed says so.
 */
@Composable
internal fun HandedIn(controller: HandedInController) {
    when (val list = controller.list) {
        HandedInListState.Loading -> Loading(stringResource(R.string.lostfound_handed_loading))
        is HandedInListState.Failed -> Problem(list.problem, onRetry = controller::retry)
        is HandedInListState.Loaded -> when {
            // Not knowing is not "nothing handed in": say why and offer to read again.
            list.unreadable -> Problem(list.staleProblem ?: LostFoundProblem.Failed, onRetry = controller::retry)
            list.items.isEmpty() -> Notice(
                stringResource(R.string.lostfound_handed_empty_title),
                stringResource(R.string.lostfound_handed_empty_body),
                null,
                {},
            )
            else -> HandedInList(controller, list)
        }
    }
}

@Composable
private fun HandedInList(controller: HandedInController, list: HandedInListState.Loaded) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(
            start = ScreenPadding, end = ScreenPadding, top = 4.dp,
            bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding(),
        ),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (list.staleProblem != null) {
            item { Banner(stringResource(R.string.lostfound_handed_stale), stringResource(R.string.lostfound_retry), controller::retry) }
        }
        items(list.items, key = { it.id }) { HandedInRow(it) }
        item {
            when {
                list.loadingMore -> Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                    val reading = stringResource(R.string.lostfound_handed_more_loading)
                    CircularProgressIndicator(Modifier.semantics { contentDescription = reading; liveRegion = LiveRegionMode.Polite })
                }
                list.moreProblem != null -> Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
                    Text(
                        stringResource(R.string.lostfound_handed_more_failed),
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                        fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    MoreButton(controller::loadMore)
                }
                list.nextCursor != null -> Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { MoreButton(controller::loadMore) }
            }
        }
    }
}

@Composable
private fun stateName(state: ItemState) = stringResource(
    when (state) {
        ItemState.InStorage -> R.string.lostfound_handed_state_in_storage
        ItemState.Reserved -> R.string.lostfound_handed_state_reserved
        ItemState.Delivered -> R.string.lostfound_handed_state_delivered
        ItemState.Unknown -> R.string.lostfound_handed_state_unknown
    },
)

@Composable
private fun HandedInRow(item: HandedInItem) {
    val state = stateName(item.state)
    val place = item.place.text()
    val day = foundOnText(item.foundOn)
    val description = stringResource(R.string.lostfound_handed_row_description, item.categoryName, place, state, day)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(14.dp)
            .semantics(mergeDescendants = true) { contentDescription = description },
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(item.categoryName, style = MaterialTheme.typography.titleSmall)
        Text(
            "$place · " + stringResource(R.string.lostfound_found_on, day),
            fontSize = 13.sp,
            lineHeight = 18.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(state, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Brand.toned())
    }
}
