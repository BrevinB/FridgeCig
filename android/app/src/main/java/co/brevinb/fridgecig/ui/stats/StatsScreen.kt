package co.brevinb.fridgecig.ui.stats

import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Share
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.sp
import co.brevinb.fridgecig.ui.components.BubbleHeroCard
import co.brevinb.fridgecig.ui.theme.LocalAppTheme
import co.brevinb.fridgecig.ui.theme.gradient
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.model.Volume
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.SectionCard
import co.brevinb.fridgecig.ui.components.SectionHeader
import co.brevinb.fridgecig.ui.components.StatTile
import co.brevinb.fridgecig.ui.theme.FcColors
import java.time.format.TextStyle
import java.util.Locale

private enum class StatsPage(val title: String) { INSIGHTS("Deeper Stats"), RECAPS("Monthly Recaps") }

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun StatsScreen(state: UiState, vm: co.brevinb.fridgecig.ui.AppViewModel, onShowPaywall: () -> Unit) {
    var page by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf<StatsPage?>(null) }
    androidx.activity.compose.BackHandler(enabled = page != null) { page = null }
    page?.let { p ->
        Column(Modifier.fillMaxSize()) {
            androidx.compose.material3.TopAppBar(
                title = { Text(p.title) },
                navigationIcon = {
                    androidx.compose.material3.IconButton(onClick = { page = null }) {
                        androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.AutoMirrored.Filled.ArrowBack, "Back")
                    }
                },
                colors = androidx.compose.material3.TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                windowInsets = androidx.compose.foundation.layout.WindowInsets(0),
            )
            when (p) {
                StatsPage.INSIGHTS -> co.brevinb.fridgecig.ui.pro.InsightsScreen(state.entries)
                StatsPage.RECAPS -> co.brevinb.fridgecig.ui.pro.MonthlyRecapsScreen(state, onShowPaywall)
            }
        }
        return
    }
    var sharingWeek by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }
    if (sharingWeek) co.brevinb.fridgecig.ui.pro.WeekRecapShare(state, onShowPaywall) { sharingWeek = false }

    val s = state.stats
    val primary = MaterialTheme.colorScheme.primary
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text("Stats", style = MaterialTheme.typography.headlineLarge, modifier = Modifier.padding(top = 8.dp))

        BubbleHeroCard(LocalAppTheme.current.gradient()) {
            Column(Modifier.fillMaxWidth().padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text("All Time Stats", color = Color.White.copy(alpha = 0.8f), fontWeight = FontWeight.Medium,
                    style = MaterialTheme.typography.bodyMedium)
                Spacer(Modifier.height(8.dp))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                    HeroStat("${s.allTimeCount}", "drinks")
                    HeroStat(Volume.total(s.allTimeOunces, state.metric), "total volume")
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            StatTile("${state.streak}", "Day streak", Modifier.weight(1f), accent = FcColors.StreakOrange)
            StatTile(String.format(Locale.getDefault(), "%.1f", s.averagePerDay), "Avg / day", Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            StatTile("${s.weekCount}", "This week", Modifier.weight(1f))
            StatTile("${s.monthCount}", "This month", Modifier.weight(1f))
        }
        if (s.weekCount > 0) {
            androidx.compose.material3.OutlinedButton(onClick = { sharingWeek = true }, modifier = Modifier.fillMaxWidth()) {
                androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Filled.Share, null)
                Text("  Share my week")
            }
        }

        co.brevinb.fridgecig.ui.pro.SpendingSection(state, vm, onShowPaywall)
        co.brevinb.fridgecig.ui.pro.InsightsSection(state, onShowPaywall) { page = StatsPage.INSIGHTS }
        co.brevinb.fridgecig.ui.pro.MonthlyRecapsSection(state, onShowPaywall) { page = StatsPage.RECAPS }

        SectionCard {
            SectionHeader("Last 7 days")
            val max = (s.last7Days.maxOfOrNull { it.second } ?: 0).coerceAtLeast(1)
            Canvas(
                Modifier.fillMaxWidth().height(140.dp).semantics {
                    contentDescription = s.last7Days.joinToString { "${it.first.dayOfWeek.getDisplayName(TextStyle.FULL, Locale.getDefault())}: ${it.second}" }
                },
            ) {
                val slot = size.width / s.last7Days.size
                val barWidth = slot * 0.55f
                s.last7Days.forEachIndexed { i, (_, count) ->
                    val h = size.height * count / max
                    drawRoundRect(
                        color = primary.copy(alpha = if (i == s.last7Days.lastIndex) 1f else 0.55f),
                        topLeft = Offset(i * slot + (slot - barWidth) / 2, size.height - h),
                        size = Size(barWidth, h.coerceAtLeast(if (count > 0) 4f else 0f)),
                        cornerRadius = CornerRadius(8f, 8f),
                    )
                }
            }
            Row(Modifier.fillMaxWidth().padding(top = 6.dp)) {
                s.last7Days.forEach { (day, count) ->
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text("$count", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                        Text(day.dayOfWeek.getDisplayName(TextStyle.NARROW, Locale.getDefault()),
                            style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }

        SectionCard {
            SectionHeader("Time of day")
            val maxHour = (s.hourHistogram.maxOrNull() ?: 0).coerceAtLeast(1)
            Canvas(Modifier.fillMaxWidth().height(90.dp)) {
                val slot = size.width / 24
                s.hourHistogram.forEachIndexed { hour, count ->
                    val h = size.height * count / maxHour
                    drawRoundRect(primary.copy(alpha = 0.75f), Offset(hour * slot + slot * 0.15f, size.height - h),
                        Size(slot * 0.7f, h), CornerRadius(4f, 4f))
                }
            }
            Row(Modifier.fillMaxWidth()) {
                listOf("12a", "6a", "12p", "6p").forEach {
                    Text(it, Modifier.weight(1f), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            s.hourHistogram.withIndex().maxByOrNull { it.value }?.takeIf { it.value > 0 }?.let { peak ->
                Text("Peak hour: ${formatHour(peak.index)}", style = MaterialTheme.typography.bodySmall,
                    modifier = Modifier.padding(top = 8.dp))
            }
        }

        SectionCard {
            SectionHeader("Favorite containers")
            if (s.countByType.isEmpty()) {
                Text("Log a few drinks to see your favorites.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            val total = s.allTimeCount.coerceAtLeast(1)
            s.countByType.entries.sortedByDescending { it.value }.take(6).forEach { (type, count) ->
                Column(Modifier.padding(vertical = 6.dp)) {
                    Row {
                        Text(type.displayName, Modifier.weight(1f), fontWeight = FontWeight.Medium)
                        Text("$count", fontWeight = FontWeight.Bold, textAlign = TextAlign.End)
                    }
                    Spacer(Modifier.height(4.dp))
                    LinearProgressIndicator(progress = { count / total.toFloat() }, modifier = Modifier.fillMaxWidth())
                }
            }
        }
        Spacer(Modifier.width(1.dp))
    }
}

private fun formatHour(h: Int): String = when {
    h == 0 -> "12 AM"
    h < 12 -> "$h AM"
    h == 12 -> "12 PM"
    else -> "${h - 12} PM"
}

@Composable
private fun HeroStat(value: String, label: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, color = Color.White, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.headlineMedium)
        Text(label.uppercase(), color = Color.White.copy(alpha = 0.8f), style = MaterialTheme.typography.labelSmall, letterSpacing = 1.sp)
    }
}
