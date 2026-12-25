package co.brevinb.fridgecig.ui.guide

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MyLocation
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Checkbox
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.FridgeCigApp
import co.brevinb.fridgecig.guide.GuideCandidate
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.ui.components.SectionHeader
import kotlinx.coroutines.launch

/**
 * Add Drink → "Where from?" for fountain drinks. Picking a restaurant saves its name on
 * the drink and, for a Diet Coke, can verify the place in the Restaurant Guide.
 */
@Composable
fun WhereFromSection(
    type: DrinkType,
    brand: BeverageBrand,
    isNow: Boolean,
    selected: GuideCandidate?,
    verify: Boolean,
    onChange: (GuideCandidate?, Boolean) -> Unit,
) {
    val guide = FridgeCigApp.instance.container.guide
    val location = rememberGuideLocation()
    val restaurants by guide.restaurants.collectAsState()
    val nearby by guide.nearby.collectAsState()
    var searching by remember { mutableStateOf(false) }
    var autoPicked by remember { mutableStateOf(false) }
    val here = location.coordinate
    val chainId = type.category.chainId

    LaunchedEffect(Unit) { guide.loadChains() }
    LaunchedEffect(here) { here?.let { guide.loadAround(it.first, it.second) } }
    val suggestions = remember(here, restaurants, nearby, chainId) {
        val c = here ?: return@remember emptyList()
        guide.candidates(c.first, c.second, 40)
            .filter { chainId == null || it.chain?.id == chainId }
            .filter { it.distanceTo(c.first, c.second) < 2000 }
            .take(8)
    }
    // Standing in a place right now? Pick it, once.
    LaunchedEffect(suggestions) {
        val c = here ?: return@LaunchedEffect
        if (!autoPicked && isNow && selected == null) {
            guide.here(c.first, c.second)?.takeIf { chainId == null || it.chain?.id == chainId }?.let {
                autoPicked = true
                onChange(it, false)
            }
        }
    }

    Column {
        SectionHeader("Where from? (optional)")
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AssistChip(onClick = { searching = true }, label = { Text("Search") }, leadingIcon = { Icon(Icons.Filled.Search, null, Modifier.size(18.dp)) })
            if (here == null && !location.isDenied) {
                AssistChip(onClick = { location.request() }, label = { Text("Near me") }, leadingIcon = { Icon(Icons.Filled.MyLocation, null, Modifier.size(18.dp)) })
            }
            val shown = (listOfNotNull(selected?.takeIf { s -> suggestions.none { it.id == s.id } }) + suggestions)
            shown.forEach { c ->
                FilterChip(
                    selected = selected?.id == c.id,
                    onClick = { if (selected?.id == c.id) onChange(null, false) else onChange(c, false) },
                    label = { Text(c.name, maxLines = 1) },
                )
            }
        }
        if (selected != null && brand == BeverageBrand.DIET_COKE) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.clickable { onChange(selected, !verify) }) {
                Checkbox(checked = verify, onCheckedChange = { onChange(selected, it) })
                Text("They poured real Diet Coke: verify ${selected.name} for everyone", style = MaterialTheme.typography.bodySmall)
            }
        }
    }

    if (searching) PlaceSearchDialog(here, onDismiss = { searching = false }) { onChange(it, false); searching = false }
}

@Composable
private fun PlaceSearchDialog(here: Pair<Double, Double>?, onDismiss: () -> Unit, onPick: (GuideCandidate) -> Unit) {
    val guide = FridgeCigApp.instance.container.guide
    var query by remember { mutableStateOf("") }
    var results by remember { mutableStateOf<List<GuideCandidate>>(emptyList()) }
    var busy by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Where from?") },
        text = {
            Column {
                OutlinedTextField(
                    query, { query = it }, singleLine = true, placeholder = { Text("Restaurant name") },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = {
                        busy = true
                        scope.launch { results = guide.search(query, here?.first, here?.second); busy = false }
                    }),
                    modifier = Modifier.fillMaxWidth(),
                )
                if (busy) Text("Searching…", Modifier.padding(top = 8.dp))
                LazyColumn(Modifier.heightIn(max = 320.dp)) {
                    items(results, key = { it.id }) { c ->
                        Column(Modifier.fillMaxWidth().clickable { onPick(c) }.padding(vertical = 8.dp)) {
                            Text(c.name, fontWeight = FontWeight.SemiBold)
                            c.address?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}
