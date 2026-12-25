package co.brevinb.fridgecig.ui.more

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.collectAsState
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.List
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.WorkspacePremium
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.foundation.clickable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.ui.AppViewModel
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.SectionCard
import co.brevinb.fridgecig.ui.history.HistoryScreen
import co.brevinb.fridgecig.ui.settings.SettingsScreen
import co.brevinb.fridgecig.ui.statecans.StateCansScreen

private enum class MoreDestination(val title: String) { HISTORY("History"), GUIDE("Restaurant Guide"), STATE_CANS("America 250 Collection"), SETTINGS("Settings") }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MoreTab(state: UiState, vm: AppViewModel, onShowPaywall: () -> Unit) {
    var destination by rememberSaveable { mutableStateOf<MoreDestination?>(null) }
    BackHandler(enabled = destination != null) { destination = null }
    val link by co.brevinb.fridgecig.ui.DeepLinks.pending.collectAsState()
    androidx.compose.runtime.LaunchedEffect(link) {
        when (link) {
            co.brevinb.fridgecig.ui.DeepLinks.Target.STATE_CANS -> destination = MoreDestination.STATE_CANS
            co.brevinb.fridgecig.ui.DeepLinks.Target.GUIDE -> destination = MoreDestination.GUIDE
            else -> return@LaunchedEffect
        }
        co.brevinb.fridgecig.ui.DeepLinks.pending.value = null
    }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text(destination?.title ?: "More", style = if (destination == null) MaterialTheme.typography.headlineLarge else MaterialTheme.typography.titleLarge) },
            navigationIcon = {
                if (destination != null) IconButton(onClick = { destination = null }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") }
            },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            windowInsets = androidx.compose.foundation.layout.WindowInsets(0),
        )
        when (destination) {
            MoreDestination.HISTORY -> HistoryScreen(state, vm, onShowPaywall)
            MoreDestination.GUIDE -> co.brevinb.fridgecig.ui.guide.GuideScreen(state, onShowPaywall)
            MoreDestination.STATE_CANS -> StateCansScreen(state, vm)
            MoreDestination.SETTINGS -> SettingsScreen(state, vm, onShowPaywall)
            null -> Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp)) {
                SectionCard {
                    Row(Icons.AutoMirrored.Filled.List, "History", "${state.entries.size} drinks logged") { destination = MoreDestination.HISTORY }
                    HorizontalDivider()
                    Row(Icons.Filled.Restaurant, "Restaurant Guide", "Who pours real Diet Coke near you") { destination = MoreDestination.GUIDE }
                    HorizontalDivider()
                    Row(Icons.Filled.Flag, "America 250 Collection", "${state.collectedStateCount} of 52 state cans") { destination = MoreDestination.STATE_CANS }
                    HorizontalDivider()
                    Row(Icons.Filled.WorkspacePremium, if (state.isPremium) "FridgeCig Pro" else "Go Pro",
                        if (state.isPremium) "Thanks for supporting FridgeCig" else "Spending, deeper stats, recaps and more", onShowPaywall)
                    HorizontalDivider()
                    Row(Icons.Filled.Settings, "Settings", "Brand, units, theme, reminders") { destination = MoreDestination.SETTINGS }
                }
            }
        }
    }
}

@Composable
private fun Row(icon: ImageVector, title: String, subtitle: String, onClick: () -> Unit) {
    ListItem(
        headlineContent = { Text(title) },
        supportingContent = { Text(subtitle) },
        leadingContent = { Icon(icon, null, tint = MaterialTheme.colorScheme.primary) },
        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
        modifier = Modifier.clickable(onClick = onClick),
    )
}
