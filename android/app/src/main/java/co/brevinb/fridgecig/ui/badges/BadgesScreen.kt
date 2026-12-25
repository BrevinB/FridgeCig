package co.brevinb.fridgecig.ui.badges

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import co.brevinb.fridgecig.ui.components.BubbleHeroCard
import co.brevinb.fridgecig.ui.theme.LocalAppTheme
import co.brevinb.fridgecig.ui.theme.gradient
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.model.Badge
import co.brevinb.fridgecig.model.BadgeType
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.BadgeMedallion
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

private enum class Filter(val label: String, val type: BadgeType?) {
    ALL("All", null), MILESTONE("Milestones", BadgeType.MILESTONE), STREAK("Streaks", BadgeType.STREAK),
    VOLUME("Volume", BadgeType.VOLUME), VARIETY("Variety", BadgeType.VARIETY),
    SPECIAL("Editions", BadgeType.SPECIAL), LIFESTYLE("Lifestyle", BadgeType.LIFESTYLE),
}

@Composable
fun BadgesScreen(state: UiState, onShowPaywall: () -> Unit = {}) {
    var filter by remember { mutableStateOf(Filter.ALL) }
    var selected by remember { mutableStateOf<Badge?>(null) }
    var sharing by remember { mutableStateOf<Badge?>(null) }
    sharing?.let { b -> BadgeShare(state, b, onShowPaywall) { sharing = null } }
    val all = state.allBadges
    val shown = all.filter { filter.type == null || it.type == filter.type }
        .sortedWith(compareByDescending<Badge> { it.isUnlocked }.thenByDescending { it.unlockedAt })
    // The secret Relapse badge never counts toward the collection.
    val earned = all.count { it.isUnlocked && !it.isSecret }
    val total = all.count { !it.isSecret }

    LazyVerticalGrid(
        columns = GridCells.Adaptive(100.dp),
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item(span = { GridItemSpan(maxLineSpan) }) {
            Column {
                Text("Badges", style = MaterialTheme.typography.headlineLarge, modifier = Modifier.padding(vertical = 8.dp))
                BubbleHeroCard(LocalAppTheme.current.gradient(), bubbleAlpha = 0.5f) {
                    Column(Modifier.padding(20.dp)) {
                        Text("Badge Collection", color = Color.White.copy(alpha = 0.8f), fontWeight = FontWeight.Medium,
                            style = MaterialTheme.typography.bodyMedium)
                        Text("$earned of $total", color = Color.White, fontWeight = FontWeight.Bold,
                            style = MaterialTheme.typography.displaySmall)
                        Spacer(Modifier.height(12.dp))
                        LinearProgressIndicator(
                            progress = { earned / total.toFloat() },
                            modifier = Modifier.fillMaxWidth().height(8.dp),
                            color = Color.White, trackColor = Color.White.copy(alpha = 0.25f),
                            drawStopIndicator = {},
                        )
                    }
                }
                Spacer(Modifier.height(12.dp))
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Filter.entries.forEach { f -> FilterChip(selected = f == filter, onClick = { filter = f }, label = { Text(f.label) }) }
                }
            }
        }
        items(shown, key = { it.id }) { badge ->
            Surface(
                onClick = { selected = badge },
                shape = RoundedCornerShape(16.dp),
                color = MaterialTheme.colorScheme.surfaceContainerLow,
            ) {
                Column(Modifier.padding(12.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    BadgeMedallion(badge.icon, Color(badge.rarity.color), badge.isUnlocked)
                    Spacer(Modifier.height(8.dp))
                    Text(
                        badge.title, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center, maxLines = 2,
                        fontWeight = FontWeight.SemiBold, modifier = Modifier.alpha(if (badge.isUnlocked) 1f else 0.5f),
                    )
                }
            }
        }
    }

    selected?.let { b ->
        AlertDialog(
            onDismissRequest = { selected = null },
            icon = { BadgeMedallion(b.icon, Color(b.rarity.color), b.isUnlocked, 72.dp) },
            title = { Text(b.title, textAlign = TextAlign.Center) },
            text = {
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
                    Text(b.rarity.displayName.uppercase(), color = Color(b.rarity.color), fontWeight = FontWeight.Bold,
                        style = MaterialTheme.typography.labelMedium)
                    Spacer(Modifier.height(8.dp))
                    Text(b.description(state.brand, state.metric), textAlign = TextAlign.Center)
                    b.unlockedAt?.let {
                        Spacer(Modifier.height(8.dp))
                        Text("Earned " + DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).format(it.atZone(ZoneId.systemDefault())),
                            color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                    }
                }
            },
            confirmButton = { TextButton(onClick = { selected = null }) { Text("Close") } },
            dismissButton = if (b.isUnlocked) {
                { TextButton(onClick = { sharing = b; selected = null }) { Text("Share") } }
            } else null,
        )
    }
}

/** The celebration card shown when a badge unlocks. */
@Composable
fun BadgeUnlockedCard(badge: Badge, brand: BeverageBrand, metric: Boolean, onShare: (() -> Unit)? = null, onDismiss: () -> Unit) {
    Surface(shape = RoundedCornerShape(28.dp), color = MaterialTheme.colorScheme.surfaceContainerLow, shadowElevation = 12.dp,
        modifier = Modifier.padding(32.dp).width(320.dp)) {
        Column(Modifier.padding(28.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text("BADGE UNLOCKED", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold,
                color = Color(badge.rarity.color))
            Spacer(Modifier.height(16.dp))
            BadgeMedallion(badge.icon, Color(badge.rarity.color), true, 96.dp)
            Spacer(Modifier.height(16.dp))
            Text(badge.title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            Text(badge.rarity.displayName, color = Color(badge.rarity.color), fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            Text(badge.description(brand, metric), textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.height(20.dp))
            Button(onClick = onDismiss, modifier = Modifier.width(160.dp)) { Text("Nice!") }
            if (onShare != null) TextButton(onClick = onShare) { Text("Share") }
        }
    }
}

/** A badge as a share card: milestones, streaks and the rest. */
@Composable
fun BadgeShare(state: UiState, badge: Badge, onShowPaywall: () -> Unit, onDismiss: () -> Unit) {
    val description = badge.description(state.brand, state.metric)
    co.brevinb.fridgecig.ui.share.ShareCardDialog(
        title = "Share Badge",
        fileName = "fridgecig-badge-${badge.id}",
        caption = co.brevinb.fridgecig.ui.share.Sharing.caption("I just unlocked ${badge.title} on FridgeCig."),
        isPremium = state.isPremium,
        onShowPaywall = onShowPaywall,
        onDismiss = onDismiss,
    ) { style -> co.brevinb.fridgecig.ui.share.BadgeCard(badge, description, style) }
}
