package co.edu.konradlorenz.kapp.ui.map.search

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import co.edu.konradlorenz.kapp.R
import co.edu.konradlorenz.kapp.data.map.SearchResult
import co.edu.konradlorenz.kapp.ui.map.floor.FloorIcons
import co.edu.konradlorenz.kapp.ui.map.floor.MapStyle
import co.edu.konradlorenz.kapp.ui.theme.Brand
import co.edu.konradlorenz.kapp.ui.theme.toned

private val FieldShape = RoundedCornerShape(18.dp)
private val RowShape = RoundedCornerShape(14.dp)

/**
 * The search field over Mapa and, under it, the shortcuts. Fixed at the top, so what is typed stays
 * in reach while the results scroll beneath. The field is one card like the others on the map; it
 * climbs into the band, as they do.
 */
@Composable
fun SearchHeader(controller: CampusSearchController, modifier: Modifier = Modifier) {
    val focus = LocalFocusManager.current
    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SearchField(controller.query, onQuery = controller::onQuery, onClear = controller::clear, focus = focus)
        if (controller.shortcuts.isNotEmpty()) {
            val label = stringResource(R.string.map_search_shortcuts)
            LazyRow(
                modifier = Modifier.fillMaxWidth().semantics { contentDescription = label },
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(controller.shortcuts, key = { it.typeCode }) { shortcut ->
                    FilterChip(
                        selected = controller.type == shortcut.typeCode,
                        onClick = { focus.clearFocus(); controller.toggle(shortcut.typeCode) },
                        label = { Text(shortcut.name) },
                        leadingIcon = FloorIcons.drawable(shortcut.iconName)?.let { icon ->
                            { Icon(painterResource(icon), contentDescription = null, modifier = Modifier.size(18.dp)) }
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun SearchField(query: String, onQuery: (String) -> Unit, onClear: () -> Unit, focus: FocusManager) {
    val hint = stringResource(R.string.map_search_hint)
    val clear = stringResource(R.string.map_search_clear)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(10.dp, FieldShape, ambientColor = Brand, spotColor = Brand)
            .clip(FieldShape)
            .background(MaterialTheme.colorScheme.surface),
    ) {
        TextField(
            value = query,
            onValueChange = onQuery,
            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
            placeholder = { Text(hint, maxLines = 1, overflow = TextOverflow.Ellipsis) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_search), contentDescription = null) },
            trailingIcon = if (query.isNotEmpty()) {
                {
                    IconButton(onClick = onClear) {
                        Icon(painterResource(R.drawable.ic_close), contentDescription = clear)
                    }
                }
            } else {
                null
            },
            singleLine = true,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
            colors = TextFieldDefaults.colors(
                focusedContainerColor = Color.Transparent,
                unfocusedContainerColor = Color.Transparent,
                focusedIndicatorColor = Color.Transparent,
                unfocusedIndicatorColor = Color.Transparent,
                disabledIndicatorColor = Color.Transparent,
            ),
        )
    }
}

/**
 * What goes under the search field for [controller]'s state. Nothing for [SearchState.Idle]: the
 * caller shows its buildings then.
 */
fun LazyListScope.searchItems(
    controller: CampusSearchController,
    style: MapStyle,
    onOpen: (SearchResult) -> Unit,
) {
    when (val state = controller.state) {
        SearchState.Idle -> Unit
        SearchState.TooShort -> item(key = "too-short") {
            Notice(title = null, body = stringResource(R.string.map_search_too_short))
        }
        SearchState.Loading -> item(key = "loading") {
            val label = stringResource(R.string.map_search_loading)
            Box(
                modifier = Modifier.fillMaxWidth().padding(24.dp).semantics { contentDescription = label; liveRegion = LiveRegionMode.Polite },
                contentAlignment = Alignment.Center,
            ) { CircularProgressIndicator() }
        }
        SearchState.Empty -> item(key = "empty") {
            val words = controller.query.trim()
            if (words.isNotEmpty()) {
                Notice(stringResource(R.string.map_search_empty_title, words), stringResource(R.string.map_search_empty_body))
            } else {
                Notice(stringResource(R.string.map_search_empty_type_title), stringResource(R.string.map_search_empty_type_body))
            }
        }
        SearchState.Offline -> item(key = "offline") {
            Notice(
                stringResource(R.string.map_search_offline_title),
                stringResource(R.string.map_search_offline_body),
                onRetry = controller::retry,
            )
        }
        SearchState.Failed -> item(key = "failed") {
            Notice(
                stringResource(R.string.map_search_failed_title),
                stringResource(R.string.map_search_failed_body),
                onRetry = controller::retry,
            )
        }
        is SearchState.Results -> {
            items(state.items, key = { "${it.buildingCode}/${it.code}" }) { ResultRow(it, style, onClick = { onOpen(it) }) }
            // One page needs no count or button: it is all there is.
            if (state.hasMore || state.moreFailed) item(key = "footer") { Footer(state, onMore = controller::loadMore) }
        }
    }
}

/** How many of how many are on screen, and the way to the rest. */
@Composable
private fun Footer(state: SearchState.Results, onMore: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            stringResource(R.string.map_search_count, state.items.size, state.total),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        when {
            state.loadingMore -> CircularProgressIndicator(Modifier.padding(top = 8.dp).size(28.dp))
            state.moreFailed -> {
                Text(
                    stringResource(R.string.map_search_more_failed),
                    modifier = Modifier.padding(top = 4.dp),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                TextButton(onClick = onMore) { Text(stringResource(R.string.map_retry)) }
            }
            state.hasMore -> TextButton(onClick = onMore) { Text(stringResource(R.string.map_search_more)) }
        }
    }
}

/** A message in the place of results, with a retry when asking again may help. */
@Composable
private fun Notice(title: String?, body: String, onRetry: (() -> Unit)? = null) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RowShape)
            .background(MaterialTheme.colorScheme.surface)
            .padding(16.dp)
            .semantics { liveRegion = LiveRegionMode.Polite },
    ) {
        title?.let { Text(it, style = MaterialTheme.typography.titleMedium) }
        Text(
            body,
            modifier = Modifier.padding(top = if (title != null) 4.dp else 0.dp),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        onRetry?.let { TextButton(onClick = it) { Text(stringResource(R.string.map_retry)) } }
    }
}

/**
 * One result: what it is called, where it is by building and floor, and - when the plan does not
 * draw it yet - that its exact place is not known. That is said calmly, in the row itself: it is a
 * fact about the map, not an error. The internal code never appears.
 */
@Composable
private fun ResultRow(result: SearchResult, style: MapStyle, onClick: () -> Unit) {
    val title = result.name ?: result.doorCode?.let { stringResource(R.string.map_search_result_room, it) }
        ?: result.typeName.orEmpty()
    val where = "${result.buildingName} · ${result.floorName}"
    // A door number the name already says ("Aula 405") is not repeated in the badge.
    val badge = result.doorCode?.takeUnless { code -> result.name?.split(' ')?.contains(code) == true }
    val unplaced = stringResource(R.string.map_search_unplaced)
    val spoken = buildString {
        append(title).append(", ").append(where)
        badge?.let { append(", ").append(stringResource(R.string.map_search_result_room, it)) }
        if (!result.placed) append(", ").append(unplaced)
    }
    val open = stringResource(R.string.map_search_open)
    val icon = style.typeIcons[result.typeCode]?.let { FloorIcons.drawable(it.material) } ?: R.drawable.ic_pin
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RowShape)
            .clickable(onClickLabel = open, onClick = onClick)
            .background(MaterialTheme.colorScheme.surface)
            .heightIn(min = 64.dp)
            .padding(14.dp)
            .semantics(mergeDescendants = true) { contentDescription = spoken },
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier.size(40.dp).clip(CircleShape).background(Brand.toned().copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = Brand.toned(), modifier = Modifier.size(22.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleSmall)
            Text(where, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (!result.placed) {
                Text(
                    unplaced,
                    modifier = Modifier.padding(top = 2.dp),
                    style = MaterialTheme.typography.bodySmall,
                    fontWeight = FontWeight.Medium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }
        }
        badge?.let {
            Text(
                it,
                modifier = Modifier
                    .clip(RoundedCornerShape(10.dp))
                    .background(Brand.toned().copy(alpha = 0.12f))
                    .padding(horizontal = 10.dp, vertical = 6.dp),
                color = Brand.toned(),
                fontWeight = FontWeight.Bold,
            )
        }
    }
}
