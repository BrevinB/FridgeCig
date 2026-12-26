package co.brevinb.fridgecig.ui

import co.brevinb.fridgecig.Telemetry
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.People
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import co.brevinb.fridgecig.model.Badge
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.ui.add.AddDrinkSheet
import co.brevinb.fridgecig.ui.badges.BadgeUnlockedCard
import co.brevinb.fridgecig.ui.badges.BadgesScreen
import co.brevinb.fridgecig.ui.home.HomeScreen
import co.brevinb.fridgecig.ui.more.MoreTab
import co.brevinb.fridgecig.ui.onboarding.OnboardingScreen
import co.brevinb.fridgecig.ui.paywall.PaywallScreen
import co.brevinb.fridgecig.ui.social.SocialScreen
import co.brevinb.fridgecig.ui.stats.StatsScreen
import co.brevinb.fridgecig.ui.theme.FridgeCigTheme

enum class RootTab(val label: String, val icon: ImageVector) {
    TODAY("Today", Icons.Filled.Home),
    SOCIAL("Social", Icons.Filled.People),
    BADGES("Badges", Icons.Filled.EmojiEvents),
    STATS("Stats", Icons.Filled.BarChart),
    MORE("More", Icons.Filled.MoreHoriz),
}

@Composable
fun FridgeCigRoot(vm: AppViewModel = viewModel()) {
    val state by vm.state.collectAsStateWithLifecycle()
    FridgeCigTheme(appTheme = if (state.isPremium) state.settings.theme else co.brevinb.fridgecig.model.AppTheme.CLASSIC) {
        if (!state.loaded) {
            Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background))
            return@FridgeCigTheme
        }

        var tab by rememberSaveable { mutableStateOf(RootTab.TODAY) }
        var showAdd by remember { mutableStateOf(false) }
        var addInitialType by remember { mutableStateOf<DrinkType?>(null) }
        var showPaywall by remember { mutableStateOf(false) }
        val badgeQueue = remember { mutableStateListOf<Badge>() }

        LaunchedEffect(Unit) { vm.badgeUnlocks.collect { badgeQueue += it } }
        val link by DeepLinks.pending.collectAsStateWithLifecycle()
        LaunchedEffect(link, state.settings.hasCompletedOnboarding) {
            if (!state.settings.hasCompletedOnboarding) return@LaunchedEffect
            when (link) {
                null -> Unit
                DeepLinks.Target.ADD_DRINK -> { showAdd = true; DeepLinks.pending.value = null }
                DeepLinks.Target.STATS -> { tab = RootTab.STATS; DeepLinks.pending.value = null }
                DeepLinks.Target.BADGES -> { tab = RootTab.BADGES; DeepLinks.pending.value = null }
                DeepLinks.Target.PAYWALL -> { showPaywall = true; DeepLinks.pending.value = null }
                DeepLinks.Target.SOCIAL -> { tab = RootTab.SOCIAL; DeepLinks.pending.value = null }
                // More opens these itself, then clears the link.
                DeepLinks.Target.STATE_CANS, DeepLinks.Target.GUIDE -> tab = RootTab.MORE
            }
        }
        var strayRoast by remember { mutableStateOf<String?>(null) }
        var sharingBadge by remember { mutableStateOf<Badge?>(null) }
        LaunchedEffect(Unit) { vm.strayRoasts.collect { strayRoast = it } }

        if (!state.settings.hasCompletedOnboarding) {
            OnboardingScreen(onFinish = { brand, firstType ->
                vm.completeOnboarding(brand)
                if (firstType != null) {
                    addInitialType = firstType
                    showAdd = true
                }
            })
        } else {
            Scaffold(
                containerColor = MaterialTheme.colorScheme.background,
                bottomBar = {
                    NavigationBar(containerColor = MaterialTheme.colorScheme.surfaceContainerLow) {
                        RootTab.entries.forEach { t ->
                            NavigationBarItem(
                                selected = tab == t,
                                onClick = {
                                    if (tab != t) Telemetry.tabSelected(t.name.lowercase())
                                    tab = t
                                },
                                icon = { Icon(t.icon, null) },
                                label = { Text(t.label) },
                            )
                        }
                    }
                },
            ) { padding ->
                Box(Modifier.padding(padding)) {
                    when (tab) {
                        RootTab.TODAY -> HomeScreen(state, vm, onAdd = { showAdd = true }, onShowPaywall = { showPaywall = true })
                        RootTab.SOCIAL -> SocialScreen(state)
                        RootTab.BADGES -> BadgesScreen(state, onShowPaywall = { showPaywall = true })
                        RootTab.STATS -> StatsScreen(state, vm, onShowPaywall = { showPaywall = true })
                        RootTab.MORE -> MoreTab(state, vm, onShowPaywall = { showPaywall = true })
                    }
                }
            }
        }

        if (showAdd) {
            LaunchedEffect(Unit) { Telemetry.addDrinkOpened() }
            AddDrinkSheet(
                state = state,
                vm = vm,
                initialType = addInitialType,
                onDismiss = { showAdd = false; addInitialType = null },
            )
        }

        strayRoast?.let { roast ->
            androidx.compose.material3.AlertDialog(
                onDismissRequest = { strayRoast = null },
                title = { Text(if (roast == co.brevinb.fridgecig.logic.RegularCokeShame.CONFESSED_LINE) "Confessed!" else "Logged… quietly") },
                text = { Text("$roast\n\n${co.brevinb.fridgecig.logic.RegularCokeShame.DOESNT_COUNT}") },
                confirmButton = { androidx.compose.material3.TextButton(onClick = { strayRoast = null }) { Text("I know what I did") } },
            )
        }

        sharingBadge?.let { b -> co.brevinb.fridgecig.ui.badges.BadgeShare(state, b, { showPaywall = true }) { sharingBadge = null } }

        if (showPaywall) {
            PaywallScreen(state, vm, onDismiss = { showPaywall = false })
        }

        // Badge celebration, one at a time.
        val current = badgeQueue.firstOrNull()
        AnimatedVisibility(current != null, enter = fadeIn() + scaleIn(initialScale = 0.8f), exit = fadeOut() + scaleOut()) {
            Box(
                Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.45f))
                    .clickable { if (badgeQueue.isNotEmpty()) badgeQueue.removeAt(0) },
                contentAlignment = Alignment.Center,
            ) {
                current?.let {
                    BadgeUnlockedCard(it, state.brand, state.metric, onShare = { sharingBadge = it; if (badgeQueue.isNotEmpty()) badgeQueue.removeAt(0) }) {
                        if (badgeQueue.isNotEmpty()) badgeQueue.removeAt(0)
                    }
                }
            }
        }
    }
}
