package co.edu.konradlorenz.kapp.ui.lostfound

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.lostfound.ItemFilter
import co.edu.konradlorenz.kapp.data.lostfound.LostFoundProblem
import co.edu.konradlorenz.kapp.data.lostfound.PublicItem
import co.edu.konradlorenz.kapp.data.lostfound.foundOnText
import co.edu.konradlorenz.kapp.data.lostfound.text
import co.edu.konradlorenz.kapp.ui.common.BrandBand
import co.edu.konradlorenz.kapp.ui.common.ScreenPadding
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.toned

private val CardShape = RoundedCornerShape(16.dp)
private val ChipShape = RoundedCornerShape(14.dp)

/**
 * Objetos perdidos, Buscar (#379): what is in storage, by category and building. A list shows what
 * it is, where and the day, and nothing else; the API never sends more to a member.
 *
 * The screen says only what it knows: a list it could not read is a message with its reason and a
 * way to try again, never an empty list. Back returns to Inicio.
 */
@Composable
fun LostFoundScreen(
    onBack: () -> Unit,
    viewModel: LostFoundViewModel = viewModel(factory = LostFoundViewModel.Factory),
) {
    val delivering = viewModel.delivering
    val delivery = viewModel.delivery
    if (delivering != null && delivery != null) {
        DeliveryScreen(delivering, delivery, onClose = viewModel::closeDelivery)
        return
    }
    val handingIn = viewModel.handingIn
    if (handingIn != null) {
        HandInScreen(
            controller = handingIn,
            categories = viewModel.search.categories,
            buildings = viewModel.search.buildings,
            onRetryOptions = {
                viewModel.search.retryCategories()
                viewModel.search.retryBuildings()
            },
            loadSpaces = viewModel::spaces,
            onClose = viewModel::closeHandIn,
        )
        return
    }
    val search = viewModel.search
    val back = stringResource(R.string.lostfound_back)
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        BrandBand(
            title = stringResource(R.string.lostfound_title),
            leading = {
                TextButton(onClick = onBack, modifier = Modifier.semantics { contentDescription = back }) {
                    Text("‹", fontSize = 26.sp, color = Color.White)
                }
            },
        )
        Tabs(
            selected = viewModel.tab,
            onSelect = {
                when (it) {
                    0 -> viewModel.showSearch()
                    1 -> viewModel.showClaims()
                    else -> viewModel.showHandedIn()
                }
            },
        )
        if (viewModel.tab == 0) {
            HandInEntry(onClick = viewModel::openHandIn)
            Filters(search)
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                when (val list = search.list) {
                    ItemListState.Loading -> Loading()
                    is ItemListState.Failed -> Problem(list.problem, onRetry = search::retry)
                    is ItemListState.Loaded -> if (list.items.isEmpty()) {
                        Empty(search, onClear = search::clearFilter)
                    } else {
                        Items(list, onMore = search::loadMore, onClaim = viewModel::openClaim)
                    }
                }
            }
        } else if (viewModel.tab == 1) {
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) { MyClaims(viewModel.claims, onAtDesk = viewModel::openDelivery) }
        } else {
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) { HandedIn(viewModel.handedIn) }
        }
    }
    val item = viewModel.claiming
    val form = viewModel.claimForm
    if (item != null && form != null) {
        ClaimSheet(item, form, onClose = { seeClaims -> viewModel.closeClaim(seeClaims) })
    }
}

/** "Encontré un objeto": the way to hand one in, always above the list, a target of at least 48 dp. */
@Composable
private fun HandInEntry(onClick: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = ScreenPadding).padding(top = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(
            stringResource(R.string.lostfound_handin_entry_hint),
            modifier = Modifier.weight(1f),
            fontSize = 13.sp,
            lineHeight = 18.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        androidx.compose.material3.OutlinedButton(onClick = onClick, modifier = Modifier.heightIn(min = 48.dp)) {
            Text(stringResource(R.string.lostfound_handin_entry), fontWeight = FontWeight.SemiBold)
        }
    }
}

/** The two filters, one beside the other, each a button of at least 48 dp that opens its choices. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Filters(search: ItemSearchController) {
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    val categoryName = (search.categories as? Options.Ready)?.values
        ?.firstOrNull { it.code == search.filter.categoryCode }?.name
    val buildingName = (search.buildings as? Options.Ready)?.values
        ?.firstOrNull { it.code == search.filter.buildingCode }?.name
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = ScreenPadding, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        FilterButton(
            label = stringResource(R.string.lostfound_filter_category),
            value = categoryName ?: stringResource(R.string.lostfound_filter_category_all),
            selected = search.filter.categoryCode != null,
            modifier = Modifier.weight(1f),
            onClick = { open = "category" },
        )
        FilterButton(
            label = stringResource(R.string.lostfound_filter_building),
            value = buildingName ?: stringResource(R.string.lostfound_filter_building_all),
            selected = search.filter.buildingCode != null,
            modifier = Modifier.weight(1f),
            onClick = { open = "building" },
        )
    }
    if (open != null) {
        ModalBottomSheet(onDismissRequest = { open = null }) {
            Column(modifier = Modifier.padding(start = 8.dp, end = 8.dp, bottom = 24.dp)) {
                if (open == "category") {
                    Choices(
                        title = stringResource(R.string.lostfound_filter_category),
                        all = stringResource(R.string.lostfound_filter_category_all),
                        options = search.categories,
                        name = { it.name },
                        code = { it.code },
                        chosen = search.filter.categoryCode,
                        onChoose = { search.setCategory(it); open = null },
                        onRetry = search::retryCategories,
                    )
                } else {
                    Choices(
                        title = stringResource(R.string.lostfound_filter_building),
                        all = stringResource(R.string.lostfound_filter_building_all),
                        options = search.buildings,
                        name = { it.name },
                        code = { it.code },
                        chosen = search.filter.buildingCode,
                        onChoose = { search.setBuilding(it); open = null },
                        onRetry = search::retryBuildings,
                    )
                }
            }
        }
    }
}

@Composable
private fun FilterButton(label: String, value: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val accent = MaterialTheme.colorScheme.primary
    val description = stringResource(R.string.lostfound_filter_description, label, value)
    Row(
        modifier = modifier
            .heightIn(min = 48.dp)
            .clip(ChipShape)
            .background(MaterialTheme.colorScheme.surface)
            .border(if (selected) 1.5.dp else 1.dp, if (selected) accent else MaterialTheme.colorScheme.outlineVariant, ChipShape)
            .clickable(onClick = onClick)
            .semantics(mergeDescendants = true) {
                role = Role.Button
                contentDescription = description
            }
            .padding(horizontal = 12.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(label, fontSize = 12.sp, lineHeight = 16.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(
                text = value,
                fontSize = 14.sp,
                lineHeight = 18.sp,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                color = if (selected) accent else MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Text("▾", fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** What one filter offers, as the API gave it, with "all" first. */
@Composable
internal fun <T> Choices(
    title: String,
    all: String,
    options: Options<T>,
    name: (T) -> String,
    code: (T) -> String,
    chosen: String?,
    onChoose: (String?) -> Unit,
    onRetry: () -> Unit,
) {
    Text(
        text = title,
        modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
        style = MaterialTheme.typography.titleMedium,
    )
    when (options) {
        Options.Loading -> Text(
            stringResource(R.string.lostfound_filter_options_loading),
            modifier = Modifier.padding(16.dp),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        is Options.Failed -> Column(modifier = Modifier.padding(horizontal = 16.dp)) {
            Text(stringResource(R.string.lostfound_filter_options_failed), color = MaterialTheme.colorScheme.onSurfaceVariant)
            TextButton(onClick = onRetry, modifier = Modifier.heightIn(min = 48.dp)) {
                Text(stringResource(R.string.lostfound_retry))
            }
        }
        is Options.Ready -> Column(modifier = Modifier.selectableGroup().verticalScroll(rememberScrollState())) {
            Choice(all, chosen == null) { onChoose(null) }
            options.values.forEach { Choice(name(it), chosen == code(it)) { onChoose(code(it)) } }
        }
    }
}

@Composable
private fun Choice(label: String, selected: Boolean, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = label,
            modifier = Modifier.weight(1f),
            fontSize = 16.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
            color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
        )
        if (selected) Text("✓", color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Bold)
    }
}

@Composable
internal fun Loading(reading: String = stringResource(R.string.lostfound_loading)) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .semantics { contentDescription = reading; liveRegion = LiveRegionMode.Polite },
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        CircularProgressIndicator()
        Text(
            text = reading,
            modifier = Modifier.padding(top = 12.dp),
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@Composable
private fun Items(list: ItemListState.Loaded, onMore: () -> Unit, onClaim: (PublicItem) -> Unit) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(
            start = ScreenPadding, end = ScreenPadding,
            bottom = 24.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding(),
        ),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        item {
            Text(
                text = stringResource(R.string.lostfound_intro),
                fontSize = 13.sp,
                lineHeight = 18.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 2.dp, vertical = 2.dp),
            )
        }
        items(list.items, key = { it.id }) { ItemRow(it, onClick = { onClaim(it) }) }
        item {
            when {
                list.loadingMore -> Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                    val reading = stringResource(R.string.lostfound_more_loading)
                    CircularProgressIndicator(
                        Modifier.size(28.dp).semantics {
                            contentDescription = reading
                            liveRegion = LiveRegionMode.Polite
                        },
                    )
                }
                list.moreProblem != null -> Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
                    Text(
                        text = stringResource(R.string.lostfound_more_failed),
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                        fontSize = 13.sp,
                        textAlign = TextAlign.Center,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    MoreButton(onMore)
                }
                list.nextCursor != null -> Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { MoreButton(onMore) }
            }
        }
    }
}

@Composable
internal fun MoreButton(onClick: () -> Unit) {
    TextButton(onClick = onClick, modifier = Modifier.heightIn(min = 48.dp)) {
        Text(stringResource(R.string.lostfound_more), fontWeight = FontWeight.SemiBold)
    }
}

/** One object: what it is, where and the day. Nothing else exists to show. */
@Composable
private fun ItemRow(item: PublicItem, onClick: () -> Unit) {
    val claimLabel = stringResource(R.string.lostfound_item_claim_action)
    val day = foundOnText(item.foundOn)
    val place = item.place.text()
    val description = stringResource(R.string.lostfound_item_description, item.categoryName, place, day)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(2.dp, CardShape, ambientColor = Brand, spotColor = Brand)
            .clip(CardShape)
            .background(MaterialTheme.colorScheme.surface)
            .heightIn(min = 72.dp)
            .clickable(onClickLabel = claimLabel, onClick = onClick)
            .semantics(mergeDescendants = true) { contentDescription = description }
            .padding(14.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(RoundedCornerShape(13.dp))
                .background(Brand.toned().copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                painter = painterResource(R.drawable.ic_lost_object),
                contentDescription = null,
                modifier = Modifier.size(24.dp),
                tint = Brand.toned(),
            )
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(item.categoryName, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurface)
            Text(place, fontSize = 13.sp, lineHeight = 18.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(
                text = stringResource(R.string.lostfound_found_on, day),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/** A `200` with no objects, and the filter it was asked with: the only way to say "none". */
@Composable
private fun Empty(search: ItemSearchController, onClear: () -> Unit) {
    val category = (search.categories as? Options.Ready)?.values?.firstOrNull { it.code == search.filter.categoryCode }?.name
    val building = (search.buildings as? Options.Ready)?.values?.firstOrNull { it.code == search.filter.buildingCode }?.name
    val filtered = search.filter != ItemFilter()
    val title = when {
        category != null && building != null -> stringResource(R.string.lostfound_empty_both, category, building)
        category != null -> stringResource(R.string.lostfound_empty_category, category)
        building != null -> stringResource(R.string.lostfound_empty_building, building)
        else -> stringResource(R.string.lostfound_empty_title)
    }
    Notice(
        title = title,
        body = stringResource(if (filtered) R.string.lostfound_empty_filtered_body else R.string.lostfound_empty_body),
        action = if (filtered) stringResource(R.string.lostfound_clear_filter) else null,
        onAction = onClear,
    )
}

/** Why the list could not be read, in the words of what is known and what is not. */
@Composable
internal fun Problem(problem: LostFoundProblem, onRetry: () -> Unit) {
    val retry = stringResource(R.string.lostfound_retry)
    when (problem) {
        LostFoundProblem.Offline -> Notice(
            stringResource(R.string.lostfound_offline_title), stringResource(R.string.lostfound_offline_body), retry, onRetry,
        )
        LostFoundProblem.Unavailable -> Notice(
            stringResource(R.string.lostfound_unavailable_title), stringResource(R.string.lostfound_unavailable_body), retry, onRetry,
        )
        is LostFoundProblem.Busy -> Notice(
            stringResource(R.string.lostfound_busy_title),
            pluralStringResource(R.plurals.lostfound_busy_body, problem.retryAfterSeconds, problem.retryAfterSeconds),
            retry,
            onRetry,
        )
        LostFoundProblem.Forbidden -> Notice(
            stringResource(R.string.lostfound_forbidden_title), stringResource(R.string.lostfound_forbidden_body), null, onRetry,
        )
        else -> Notice(
            stringResource(R.string.lostfound_failed_title), stringResource(R.string.lostfound_failed_body), retry, onRetry,
        )
    }
}

@Composable
internal fun Notice(title: String, body: String, action: String?, onAction: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .navigationBarsPadding()
            .padding(horizontal = 24.dp, vertical = 16.dp)
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            modifier = Modifier
                .size(72.dp)
                .clip(RoundedCornerShape(36.dp))
                .background(Brand.toned().copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(R.drawable.ic_lost_object), contentDescription = null, modifier = Modifier.size(34.dp), tint = Brand.toned())
        }
        Text(
            text = title,
            modifier = Modifier.padding(top = 14.dp),
            style = MaterialTheme.typography.titleMedium,
            textAlign = TextAlign.Center,
            color = MaterialTheme.colorScheme.onSurface,
        )
        Text(
            text = body,
            modifier = Modifier.padding(top = 6.dp),
            fontSize = 14.sp,
            lineHeight = 20.sp,
            textAlign = TextAlign.Center,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        if (action != null) {
            TextButton(onClick = onAction, modifier = Modifier.padding(top = 8.dp).heightIn(min = 48.dp)) {
                Text(action, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}
