package co.brevinb.fridgecig.ui.home

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AcUnit
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.WorkspacePremium
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableIntStateOf
import co.brevinb.fridgecig.ui.components.AmbientBubbles
import co.brevinb.fridgecig.ui.components.FizzBurst
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.brevinb.fridgecig.model.AppTheme
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.Volume
import co.brevinb.fridgecig.ui.AppViewModel
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.DrinkRow
import co.brevinb.fridgecig.ui.components.SectionCard
import co.brevinb.fridgecig.ui.components.SectionHeader
import co.brevinb.fridgecig.ui.history.EditEntryDialog
import co.brevinb.fridgecig.ui.theme.FcColors
import co.brevinb.fridgecig.ui.theme.LocalAppTheme
import co.brevinb.fridgecig.ui.theme.composeColor
import co.brevinb.fridgecig.ui.theme.gradient
import androidx.compose.foundation.isSystemInDarkTheme
import java.time.LocalDate
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(state: UiState, vm: AppViewModel, onAdd: () -> Unit, onShowPaywall: () -> Unit) {
    var editing by remember { mutableStateOf<DrinkEntry?>(null) }
    val today = LocalDate.now()
    val todays = state.entries.filter { it.day() == today }
    val showUpsell = !state.isPremium && state.stats.allTimeCount >= 5 &&
        !state.settings.upsellDrinkTriggerShown && state.settings.canShowUpsellToday

    Box(Modifier.fillMaxSize()) {
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(start = 16.dp, end = 16.dp, bottom = 96.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            item {
                TopAppBar(
                    title = { Text("FridgeCig", style = MaterialTheme.typography.headlineLarge) },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                    windowInsets = androidx.compose.foundation.layout.WindowInsets(0),
                )
            }
            item { TodaySummaryCard(state) }
            item {
                SectionCard {
                    SectionHeader("Today's drinks")
                    if (todays.isEmpty()) {
                        Text(
                            "Nothing logged yet today. Tap + when you crack one open.",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(vertical = 12.dp),
                        )
                    } else {
                        todays.forEachIndexed { i, entry ->
                            if (i > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.4f))
                            DrinkRow(entry, state.metric, modifier = Modifier.clickable { editing = entry })
                        }
                    }
                }
            }
            if (showUpsell) {
                item { UpsellBanner(onTap = onShowPaywall, onDismiss = { vm.markDrinkUpsellShown() }) }
            }
        }

        // iOS fires a fizz burst when a drink is logged; key off today's count going up.
        var burst by remember { mutableIntStateOf(0) }
        var lastCount by remember { mutableIntStateOf(todays.size) }
        LaunchedEffect(todays.size) {
            if (todays.size > lastCount) burst++
            lastCount = todays.size
        }
        FizzBurst(burst, state.brand.composeColor(), Modifier.matchParentSize())

        FloatingActionButton(
            onClick = onAdd,
            containerColor = state.brand.composeColor(),
            contentColor = Color.White,
            shape = androidx.compose.foundation.shape.CircleShape,
            modifier = Modifier.align(Alignment.BottomEnd).padding(20.dp).size(60.dp),
        ) { Icon(Icons.Filled.Add, "Log a drink", Modifier.size(28.dp)) }
    }

    editing?.let { entry ->
        EditEntryDialog(entry, state.metric, onDismiss = { editing = null }, onSave = { vm.update(it); editing = null },
            onDelete = { vm.delete(entry); editing = null })
    }
}

@Composable
private fun TodaySummaryCard(state: UiState) {
    val haptics = LocalHapticFeedback.current
    var showStreakInfo by remember { mutableStateOf(false) }
    val classic = LocalAppTheme.current == AppTheme.CLASSIC
    val dark = isSystemInDarkTheme()
    val background: Brush = when {
        !classic -> LocalAppTheme.current.gradient()
        dark -> Brush.linearGradient(listOf(Color(0xFF3A3A3C), Color(0xFF1C1C1E), Color(0xFF2C2C2E)))
        else -> Brush.linearGradient(listOf(Color(0xFFF7F7F9), Color(0xFFE5E5EA), Color(0xFFF2F2F7)))
    }
    val primaryText = if (classic) state.brand.composeColor() else Color.White
    val secondaryText = if (classic) FcColors.DarkSilver else Color.White.copy(alpha = 0.8f)
    val valueText = if (classic) MaterialTheme.colorScheme.onSurface else Color.White

    val countScale by animateFloatAsState(
        targetValue = 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy),
        label = "count",
    )

    Box(
        Modifier.fillMaxWidth().height(280.dp).clip(RoundedCornerShape(24.dp)).background(background),
    ) {
        AmbientBubbles(Modifier.matchParentSize(), count = 8)
        Column(Modifier.fillMaxSize().padding(24.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("TODAY", fontWeight = FontWeight.Bold, letterSpacing = 2.sp, fontSize = 12.sp, color = primaryText,
                    modifier = Modifier.weight(1f))
                if (state.streak > 0) {
                    Row(
                        Modifier.clip(RoundedCornerShape(50)).background(FcColors.StreakOrange.copy(alpha = 0.15f))
                            .clickable { haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove); showStreakInfo = true }
                            .padding(horizontal = 10.dp, vertical = 5.dp)
                            .semantics { contentDescription = "${state.streak} day streak" },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Filled.LocalFireDepartment, null, Modifier.size(14.dp), tint = FcColors.StreakOrange)
                        Spacer(Modifier.width(3.dp))
                        Text("${state.streak}", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = FcColors.StreakOrange)
                        if (state.streakIncludesFreeze) {
                            Spacer(Modifier.width(3.dp))
                            Icon(Icons.Filled.AcUnit, null, Modifier.size(12.dp), tint = FcColors.FreezeCyan)
                        }
                    }
                }
            }
            Spacer(Modifier.weight(1f))
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    "${state.stats.todayCount}",
                    style = MaterialTheme.typography.displayLarge,
                    color = primaryText,
                    modifier = Modifier.scale(countScale),
                )
                Text(
                    if (state.stats.todayCount == 1) state.brand.shortName else "${state.brand.shortName}s",
                    fontWeight = FontWeight.SemiBold, letterSpacing = 1.5.sp, color = secondaryText,
                )
            }
            Spacer(Modifier.weight(1f))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
                val (vol, _) = Volume.dayParts(state.stats.todayOunces, state.metric)
                HeroStat(vol, Volume.dayUnitName(state.metric).uppercase(), valueText, secondaryText)
                StatDivider(classic)
                HeroStat(String.format(Locale.getDefault(), "%.1f", state.stats.averagePerDay), "AVG/DAY", valueText, secondaryText)
                StatDivider(classic)
                HeroStat("${state.stats.weekCount}", "THIS WEEK", valueText, secondaryText)
            }
        }
    }

    if (showStreakInfo) StreakInfoDialog(state) { showStreakInfo = false }
}

@Composable
private fun HeroStat(value: String, label: String, valueColor: Color, labelColor: Color) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = valueColor, maxLines = 1)
        Text(label, fontSize = 10.sp, fontWeight = FontWeight.Medium, letterSpacing = 1.sp, color = labelColor)
    }
}

@Composable
private fun StatDivider(classic: Boolean) {
    Box(Modifier.width(1.dp).height(30.dp).background(if (classic) FcColors.Silver.copy(alpha = 0.5f) else Color.White.copy(alpha = 0.3f)))
}

@Composable
private fun StreakInfoDialog(state: UiState, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        icon = { Icon(Icons.Filled.LocalFireDepartment, null, tint = FcColors.StreakOrange) },
        title = { Text("${state.streak}-day streak") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Log at least one drink every day to keep your streak going.")
                if (state.isPremium) {
                    Text("Streak freezes: ${state.settings.streakFreezeCount} available. One is used automatically if you miss a day.")
                } else {
                    Text("Pro adds 3 streak freezes a month that kick in automatically when you miss a day.")
                }
                if (state.streakIncludesFreeze) Text("❄️ This streak includes a frozen day.")
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Got it") } },
    )
}

@Composable
private fun UpsellBanner(onTap: () -> Unit, onDismiss: () -> Unit) {
    Surface(
        shape = RoundedCornerShape(20.dp),
        color = Color.Transparent,
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp))
            .background(Brush.linearGradient(listOf(Color(0xFFAF52DE), Color(0xFFFF2D55))))
            .clickable(onClick = onTap),
    ) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Filled.WorkspacePremium, null, tint = Color.White, modifier = Modifier.size(32.dp))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text("5 drinks in!", color = Color.White, fontWeight = FontWeight.Bold)
                Text("Protect your streak with freezes and unlock themes with Pro.", color = Color.White.copy(alpha = 0.9f),
                    style = MaterialTheme.typography.bodySmall)
            }
            IconButton(onClick = onDismiss) { Icon(Icons.Filled.Close, "Dismiss", tint = Color.White) }
        }
    }
}
