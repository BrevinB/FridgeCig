package co.brevinb.fridgecig.ui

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
                                onClick = { tab = t },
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
                        RootTab.BADGES -> BadgesScreen(state)
                        RootTab.STATS -> StatsScreen(state)
                        RootTab.MORE -> MoreTab(state, vm, onShowPaywall = { showPaywall = true })
                    }
                }
            }
        }

        if (showAdd) {
            AddDrinkSheet(
                state = state,
                vm = vm,
                initialType = addInitialType,
                onDismiss = { showAdd = false; addInitialType = null },
            )
        }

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
                current?.let { BadgeUnlockedCard(it, state.brand, state.metric) { if (badgeQueue.isNotEmpty()) badgeQueue.removeAt(0) } }
            }
        }
    }
}
