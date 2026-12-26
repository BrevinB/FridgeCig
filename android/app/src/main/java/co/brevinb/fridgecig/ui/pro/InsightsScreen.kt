package co.brevinb.fridgecig.ui.pro

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.ShowChart
import androidx.compose.material.icons.filled.Timeline
import androidx.compose.material.icons.filled.ViewWeek
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.brevinb.fridgecig.logic.DrinkInsights
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.theme.FcColors
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.TextStyle
import java.time.temporal.TemporalAdjusters
import java.util.Locale
import kotlin.math.roundToInt

val InsightsIndigo = Color(0xFF5856D6)

fun hourLabel(h: Int): String = when {
    h == 0 -> "12 AM"
    h < 12 -> "$h AM"
    h == 12 -> "12 PM"
    else -> "${h - 12} PM"
}

private fun DayOfWeek.full() = getDisplayName(TextStyle.FULL, Locale.getDefault())

/** Stats → Deeper Stats teaser that opens the full screen. */
@Composable
fun InsightsSection(state: UiState, onShowPaywall: () -> Unit, onOpen: () -> Unit) {
    val insights = remember(state.entries) { DrinkInsights(state.entries) }
    ProSectionCard("Deeper Stats", Icons.Filled.ShowChart, InsightsIndigo) {
        ProGate(state.isPremium, "Deeper Stats", "insights", onShowPaywall) {
            Column(Modifier.clickable(onClick = onOpen), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                YearHeatMap(insights.dayCounts, Modifier.fillMaxWidth().height(96.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    insights.peakHour?.let { Chip("Peak hour", hourLabel(it)) }
                    insights.peakWeekday?.let { Chip("Top day", it.full()) }
                    Spacer(Modifier.weight(1f))
                    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, "Open Deeper Stats")
                }
            }
        }
    }
}

@Composable
private fun Chip(label: String, value: String) {
    Column(Modifier.padding(end = 14.dp)) {
        Text(label.uppercase(), style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(value, fontWeight = FontWeight.SemiBold)
    }
}

/** The full Deeper Stats screen. */
@Composable
fun InsightsScreen(entries: List<DrinkEntry>) {
    val insights = remember(entries) { DrinkInsights(entries) }
    val red = FcColors.DietCokeRed
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        ProSectionCard("Your Year", Icons.Filled.CalendarMonth, red) {
            YearHeatMap(insights.dayCounts, Modifier.fillMaxWidth().height(112.dp))
            Text("Each square is a day. Darker means more drinks.", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
        }
        ProSectionCard("Time of Day", Icons.Filled.Schedule, Color(0xFFFF9500)) {
            Bars(insights.hourly.toList(), insights.peakHour, red, Modifier.fillMaxWidth().height(140.dp))
            Row(Modifier.fillMaxWidth()) {
                listOf("12a", "6a", "12p", "6p").forEach {
                    Text(it, Modifier.weight(1f), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            insights.peakHour?.let { Text("You reach for one most around ${hourLabel(it)}.", Modifier.padding(top = 8.dp)) }
        }
        ProSectionCard("Day of Week", Icons.Filled.ViewWeek, Color(0xFF007AFF)) {
            val blue = Color(0xFF007AFF)
            Bars(insights.weekday.toList(), insights.peakWeekday?.let { it.value - 1 }, blue, Modifier.fillMaxWidth().height(140.dp))
            Row(Modifier.fillMaxWidth()) {
                DayOfWeek.entries.forEach {
                    Text(it.getDisplayName(TextStyle.SHORT, Locale.getDefault()), Modifier.weight(1f),
                        style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            insights.peakWeekday?.let { Text("${it.full()}s are your biggest day.", Modifier.padding(top = 8.dp)) }
        }
        ProSectionCard("Last 12 Months", Icons.Filled.Timeline, InsightsIndigo) {
            Bars(insights.months.map { it.second }, null, InsightsIndigo, Modifier.fillMaxWidth().height(150.dp))
            Row(Modifier.fillMaxWidth()) {
                insights.months.forEachIndexed { i, (m, _) ->
                    Text(if (i % 2 == 0) m.month.getDisplayName(TextStyle.NARROW, Locale.getDefault()) else "",
                        Modifier.weight(1f), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
        ProSectionCard("Caffeine This Month", Icons.Filled.Bolt, Color(0xFFFFCC00)) {
            Row(verticalAlignment = Alignment.Bottom) {
                Text("${insights.caffeineThisMonthMg.roundToInt()}", fontSize = 34.sp, fontWeight = FontWeight.Black)
                Text(" mg", style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            insights.caffeinePerLoggedDayMg?.let {
                Text("About ${it.roundToInt()} mg on days you logged. Based on 46 mg per 12 oz Diet Coke and 34 mg per 12 oz Coke Zero.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

/** Simple bar chart; the highlighted bar is full strength. */
@Composable
private fun Bars(values: List<Int>, highlight: Int?, color: Color, modifier: Modifier) {
    val max = (values.maxOrNull() ?: 0).coerceAtLeast(1)
    Canvas(modifier.semantics { contentDescription = values.joinToString() }) {
        val slot = size.width / values.size
        values.forEachIndexed { i, v ->
            val h = size.height * v / max
            drawRoundRect(
                color.copy(alpha = if (highlight == null || i == highlight) 0.9f else 0.35f),
                Offset(i * slot + slot * 0.15f, size.height - h),
                Size(slot * 0.7f, h.coerceAtLeast(if (v > 0) 3f else 0f)),
                CornerRadius(4f, 4f),
            )
        }
    }
}

/** GitHub-style grid of days, newest week on the right. Matches iOS YearHeatMap. */
@Composable
fun YearHeatMap(dayCounts: Map<LocalDate, Int>, modifier: Modifier = Modifier, weeks: Int = 53, color: Color = FcColors.DietCokeRed) {
    val empty = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.15f)
    val max = (dayCounts.values.maxOrNull() ?: 1).coerceAtLeast(1)
    BoxWithConstraints(modifier.semantics { contentDescription = "Heat map of days with drinks logged over recent weeks" }) {
        Canvas(Modifier.fillMaxSize()) {
            val gap = 2.dp.toPx()
            val side = ((size.height - gap * 6) / 7).coerceAtLeast(2f)
            val columns = minOf(weeks, ((size.width + gap) / (side + gap)).toInt()).coerceAtLeast(1)
            val today = LocalDate.now()
            val thisWeekStart = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
            val first = thisWeekStart.minusWeeks((columns - 1).toLong())
            val startX = size.width - columns * (side + gap) + gap
            for (w in 0 until columns) for (d in 0 until 7) {
                val date = first.plusDays((w * 7 + d).toLong())
                if (date.isAfter(today)) continue
                val count = dayCounts[date] ?: 0
                val c = if (count == 0) empty else color.copy(alpha = 0.3f + 0.7f * count / max)
                drawRoundRect(c, Offset(startX + w * (side + gap), d * (side + gap)), Size(side, side), CornerRadius(side * 0.25f))
            }
        }
    }
}
