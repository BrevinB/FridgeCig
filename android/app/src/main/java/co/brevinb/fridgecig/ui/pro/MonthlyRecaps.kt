package co.brevinb.fridgecig.ui.pro

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.EventRepeat
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.logic.MonthRecap
import co.brevinb.fridgecig.logic.WeekRecaps
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.share.MonthRecapCard
import co.brevinb.fridgecig.ui.share.ShareCardDialog
import co.brevinb.fridgecig.ui.share.Sharing
import co.brevinb.fridgecig.ui.share.WeekRecapCard
import java.time.YearMonth
import java.time.format.TextStyle
import java.util.Locale

val RecapOrange = Color(0xFFFF9500)

private fun YearMonth.title() = "${month.getDisplayName(TextStyle.FULL, Locale.getDefault())} $year"

/** Stats → Monthly Recaps teaser that opens the list. */
@Composable
fun MonthlyRecapsSection(state: UiState, onShowPaywall: () -> Unit, onOpen: () -> Unit) {
    ProSectionCard("Monthly Recaps", Icons.Filled.EventRepeat, RecapOrange) {
        ProGate(state.isPremium, "Monthly Recaps", "recaps", onShowPaywall) {
            Row(Modifier.clickable(onClick = onOpen), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Your month, wrapped", fontWeight = FontWeight.Bold)
                    Text("A shareable card for every month you've logged.", color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodyMedium)
                }
                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, "Open Monthly Recaps")
            }
        }
    }
}

/** Every month with a drink, newest first. Tapping one opens its card. */
@Composable
fun MonthlyRecapsScreen(state: UiState, onShowPaywall: () -> Unit) {
    val months = remember(state.entries) { MonthRecap.months(state.entries) }
    var open by remember { mutableStateOf<YearMonth?>(null) }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        if (months.isEmpty()) item { Text("Log a drink and your first recap shows up here.", color = MaterialTheme.colorScheme.onSurfaceVariant) }
        items(months, key = { it.toString() }) { m ->
            ListItem(
                headlineContent = { Text(m.title(), fontWeight = FontWeight.Medium) },
                trailingContent = { Text("${state.entries.count { YearMonth.from(it.day()) == m }} drinks", color = MaterialTheme.colorScheme.onSurfaceVariant) },
                colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                modifier = Modifier.clickable { open = m },
            )
            HorizontalDivider()
        }
    }
    open?.let { month ->
        val recap = remember(month, state.entries) { MonthRecap.make(month, state.entries) }
        if (recap == null) { open = null; return@let }
        ShareCardDialog(
            title = month.title(),
            fileName = "fridgecig-recap-$month",
            caption = Sharing.caption("My ${month.title()} in ${recap.topBrand?.shortName ?: "DC"}s, tracked with FridgeCig."),
            isPremium = state.isPremium,
            onShowPaywall = onShowPaywall,
            onDismiss = { open = null },
            // Recaps are already a Pro feature, so every style comes with them.
            allStylesFree = true,
        ) { style -> MonthRecapCard(recap, state.entries, state.metric, style) }
    }
}

/** Weekly recap share, free for everyone (iOS shares it from the recap sheet). */
@Composable
fun WeekRecapShare(state: UiState, onShowPaywall: () -> Unit, onDismiss: () -> Unit) {
    val recap = remember(state.entries) { WeekRecaps.current(state.entries) }
    ShareCardDialog(
        title = "Weekly Recap",
        fileName = "fridgecig-week-${recap.start}",
        caption = Sharing.caption("My week: ${recap.drinks} ${state.brand.shortName}s, tracked with FridgeCig."),
        isPremium = state.isPremium,
        onShowPaywall = onShowPaywall,
        onDismiss = onDismiss,
    ) { style -> WeekRecapCard(recap, state.brand, state.streak, state.metric, style) }
}
