package co.brevinb.fridgecig.ui.guide

import co.brevinb.fridgecig.Telemetry
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Fullscreen
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.MyLocation
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import co.brevinb.fridgecig.FridgeCigApp
import co.brevinb.fridgecig.guide.DietPour
import co.brevinb.fridgecig.guide.GuideCandidate
import co.brevinb.fridgecig.guide.GuideService
import co.brevinb.fridgecig.guide.MyPlaceReport
import co.brevinb.fridgecig.guide.PlaceVerdict
import co.brevinb.fridgecig.guide.distanceM
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.ProPill
import co.brevinb.fridgecig.ui.components.SectionCard
import kotlinx.coroutines.launch
import java.util.Locale

fun formatDistance(m: Double, metric: Boolean): String =
    if (metric) {
        if (m < 1000) "${m.toInt()} m" else String.format(Locale.getDefault(), "%.1f km", m / 1000)
    } else {
        val ft = m * 3.28084
        if (ft < 1000) "${ft.toInt()} ft" else String.format(Locale.getDefault(), "%.1f mi", m / 1609.34)
    }

/** More → Restaurant Guide: who pours real Diet Coke near you. Matches iOS RestaurantGuideView. */
@Composable
fun GuideScreen(state: UiState, onShowPaywall: () -> Unit) {
    val guide = FridgeCigApp.instance.container.guide
    val location = rememberGuideLocation()
    val restaurants by guide.restaurants.collectAsState()
    val nearby by guide.nearby.collectAsState()
    val chains by guide.chains.collectAsState()
    val loading by guide.loading.collectAsState()
    val error by guide.error.collectAsState()
    val scope = rememberCoroutineScope()
    var query by rememberSaveable { mutableStateOf("") }
    var results by remember { mutableStateOf<List<GuideCandidate>?>(null) }
    var searching by remember { mutableStateOf(false) }
    var selected by remember { mutableStateOf<GuideCandidate?>(null) }
    var showFullMap by remember { mutableStateOf(false) }
    var showMyReports by remember { mutableStateOf(false) }
    var showIntro by rememberSaveable { mutableStateOf(true) }
    var savedMessage by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) { Telemetry.guideOpened() }

    val here = location.coordinate
    LaunchedEffect(Unit) { guide.loadChains() }
    LaunchedEffect(here) { here?.let { (lat, lng) -> guide.loadAround(lat, lng) } }
    val candidates = remember(here, restaurants, nearby, chains) { here?.let { guide.candidates(it.first, it.second) }.orEmpty() }

    fun quickReport(c: GuideCandidate, pour: DietPour) = scope.launch {
        runCatching { guide.submitReport(c, pour) }
            .onSuccess { savedMessage = "Saved: ${c.name} · ${pour.title}" }
            .onFailure { savedMessage = GuideService.OFFLINE }
    }

    LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (showIntro) item {
            SectionCard {
                Row {
                    Column(Modifier.weight(1f)) {
                        Text("Real Diet Coke, or an imposter?", fontWeight = FontWeight.Bold)
                        Text("See what places near you pour before you order. Been somewhere? Tap Real Diet Coke or Something else to verify it for everyone. Faded pins are chain defaults nobody has checked yet.",
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    IconButton(onClick = { showIntro = false }) { Icon(Icons.Filled.Close, "Dismiss") }
                }
            }
        }
        item {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it; if (it.isBlank()) results = null },
                placeholder = { Text("Search restaurants or places") },
                leadingIcon = { Icon(Icons.Filled.Search, null) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = {
                    searching = true
                    scope.launch { results = guide.search(query, here?.first, here?.second); searching = false }
                }),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        savedMessage?.let { msg -> item { Text(msg, color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.SemiBold) } }
        results?.let { found ->
            item { Text("Results", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold) }
            if (searching) item { Row { CircularProgressIndicator(Modifier.size(20.dp)); Text("  Searching…") } }
            else if (found.isEmpty()) item { Text("Nothing found. Try a different name.", color = MaterialTheme.colorScheme.onSurfaceVariant) }
            items(found, key = { "r-${it.id}" }) { c -> PlaceRow(c, here, state.metric, { selected = c }, null) }
        }
        if (results == null) {
            if (here == null) item {
                SectionCard {
                    if (location.isDenied) {
                        Text("Turn on location in Settings to see places near you. Search still works.",
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    } else {
                        Text("See places near you", fontWeight = FontWeight.Bold)
                        Text("FridgeCig uses your location only while the guide is open.", style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Spacer(Modifier.height(8.dp))
                        Button(onClick = { location.request() }) { Icon(Icons.Filled.MyLocation, null); Text("  Use my location") }
                    }
                }
            } else {
                item {
                    Box(Modifier.fillMaxWidth().height(240.dp).clip(RoundedCornerShape(20.dp))) {
                        GuideMap(candidates, here, here, Modifier.fillMaxSize(), onSelect = { selected = it })
                        FilledTonalButton(onClick = { showFullMap = true }, modifier = Modifier.align(Alignment.TopEnd).padding(8.dp)) {
                            Icon(Icons.Filled.Fullscreen, null); Text(" Full Map")
                        }
                    }
                }
                item {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Near You", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        TextButton(onClick = { if (state.isPremium) showMyReports = true else { Telemetry.proGateTapped("allyMap"); onShowPaywall() } }) {
                            Text("My Reports  "); if (!state.isPremium) ProPill()
                        }
                    }
                }
                when {
                    candidates.isEmpty() && loading -> item { Row { CircularProgressIndicator(Modifier.size(20.dp)); Text("  Finding places near you…") } }
                    candidates.isEmpty() -> item {
                        Text(error ?: "No restaurants found nearby. Search for one above.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    else -> items(candidates.take(30), key = { it.id }) { c ->
                        PlaceRow(c, here, state.metric, { selected = c }) { pour -> quickReport(c, pour) }
                    }
                }
            }
        }
        item { Text("Map data © OpenStreetMap contributors", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
    }

    selected?.let { PlaceDetailSheet(it) { selected = null } }
    if (showFullMap) FullGuideMap(state, here, onShowPaywall) { showFullMap = false }
    if (showMyReports) MyReportsDialog { showMyReports = false }
}

@Composable
private fun PlaceRow(c: GuideCandidate, here: Pair<Double, Double>?, metric: Boolean, onOpen: () -> Unit, onQuick: ((DietPour) -> Unit)?) {
    val (verdict, fromChain) = c.verdict
    SectionCard(Modifier.clickable(onClick = onOpen)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(c.name, fontWeight = FontWeight.SemiBold, maxLines = 1)
                val sub = listOfNotNull(here?.let { formatDistance(c.distanceTo(it.first, it.second), metric) }, c.address).joinToString(" · ")
                if (sub.isNotEmpty()) Text(sub, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
            }
            VerdictChip(verdict, fromChain)
        }
        if (onQuick != null) {
            Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TextButton(onClick = { onQuick(DietPour.DIET_COKE) }) { Text("✓ Real Diet Coke", color = Color(PlaceVerdict.ALLY.color)) }
                TextButton(onClick = onOpen) { Text("✗ Something else") }
            }
        }
    }
}

/** Full-screen map. Free around you; Pro adds the Allies/Imposters filter and browsing anywhere. */
@Composable
private fun FullGuideMap(state: UiState, here: Pair<Double, Double>?, onShowPaywall: () -> Unit, onDismiss: () -> Unit) {
    val guide = FridgeCigApp.instance.container.guide
    val restaurants by guide.restaurants.collectAsState()
    val nearby by guide.nearby.collectAsState()
    val scope = rememberCoroutineScope()
    var filter by remember { mutableStateOf(0) } // 0 all, 1 allies, 2 imposters
    var viewCenter by remember { mutableStateOf(here) }
    var outside by remember { mutableStateOf(false) }
    var selected by remember { mutableStateOf<GuideCandidate?>(null) }
    var query by remember { mutableStateOf("") }
    var focus by remember { mutableStateOf(here) }

    val places = remember(viewCenter, restaurants, nearby, filter) {
        val p = viewCenter ?: return@remember emptyList()
        guide.candidates(p.first, p.second, 200).filter {
            when (filter) {
                1 -> it.verdict.first == PlaceVerdict.ALLY
                2 -> it.verdict.first == PlaceVerdict.IMPOSTER
                else -> true
            }
        }
    }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize()) {
            Box(Modifier.fillMaxSize()) {
                GuideMap(
                    places, here, focus, Modifier.fillMaxSize(), zoom = 13.0,
                    onSelect = { selected = it },
                    onCameraIdle = { lat, lng, span ->
                        val far = here?.let { distanceM(it.first, it.second, lat, lng) > GuideService.FREE_RADIUS_M } ?: false
                        outside = far
                        if (state.isPremium || !far) {
                            viewCenter = lat to lng
                            scope.launch {
                                guide.loadNearby(lat, lng, radiusM = maxOf(span, 2000.0))
                                guide.loadRestaurants(lat, lng, radiusM = (span / 2).coerceIn(800.0, 5000.0))
                            }
                        }
                    },
                )
                Column(Modifier.systemBarsPadding().padding(12.dp).clip(RoundedCornerShape(14.dp))
                    .then(Modifier).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Surface(shape = RoundedCornerShape(14.dp), tonalElevation = 3.dp, shadowElevation = 4.dp) {
                        Column(Modifier.padding(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                SingleChoiceSegmentedButtonRow(Modifier.weight(1f)) {
                                    listOf("All", "Allies", "Imposters").forEachIndexed { i, label ->
                                        val locked = i > 0 && !state.isPremium
                                        SegmentedButton(
                                            selected = filter == i,
                                            onClick = { if (locked) { Telemetry.proGateTapped("allyMap"); onShowPaywall() } else filter = i },
                                            shape = SegmentedButtonDefaults.itemShape(i, 3),
                                            icon = { if (locked) Icon(Icons.Filled.Lock, null, Modifier.size(14.dp)) },
                                        ) { Text(label, maxLines = 1) }
                                    }
                                }
                                IconButton(onClick = onDismiss) { Icon(Icons.Filled.Close, "Close") }
                            }
                            if (state.isPremium) {
                                OutlinedTextField(
                                    query, { query = it }, singleLine = true,
                                    placeholder = { Text("Go to a city") },
                                    leadingIcon = { Icon(Icons.Filled.Search, null) },
                                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                                    keyboardActions = KeyboardActions(onSearch = {
                                        scope.launch {
                                            guide.search(query, null, null).firstOrNull()?.let { focus = it.latitude to it.longitude }
                                        }
                                    }),
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            } else if (outside) {
                                Button(onClick = { Telemetry.proGateTapped("allyMap"); onShowPaywall() }, modifier = Modifier.fillMaxWidth()) {
                                    Icon(Icons.Filled.Lock, null); Text("  Browse other cities with Pro")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    selected?.let { PlaceDetailSheet(it) { selected = null } }
}

@Composable
private fun MyReportsDialog(onDismiss: () -> Unit) {
    val guide = FridgeCigApp.instance.container.guide
    var reports by remember { mutableStateOf<List<MyPlaceReport>?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var open by remember { mutableStateOf<GuideCandidate?>(null) }
    LaunchedEffect(Unit) { runCatching { guide.myReports() }.onSuccess { reports = it }.onFailure { error = GuideService.OFFLINE } }
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().padding(16.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("My Reports", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    IconButton(onClick = onDismiss) { Icon(Icons.Filled.Close, "Close") }
                }
                when {
                    error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
                    reports == null -> CircularProgressIndicator()
                    reports!!.isEmpty() -> Text("You haven't reported a restaurant yet.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    else -> LazyColumn {
                        items(reports!!, key = { it.placeId }) { r ->
                            Column(Modifier.fillMaxWidth().clickable {
                                open = GuideCandidate(r.placeId, r.name, r.address, r.latitude, r.longitude)
                            }.padding(vertical = 10.dp)) {
                                Text(r.name, fontWeight = FontWeight.SemiBold)
                                Text("${r.pour.title} · ${r.updatedAt.take(10)}", style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            HorizontalDivider()
                        }
                    }
                }
            }
        }
    }
    open?.let { c ->
        LaunchedEffect(c) { guide.loadNearby(c.latitude, c.longitude, force = true) }
        PlaceDetailSheet(c) { open = null }
    }
}
