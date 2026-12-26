package co.brevinb.fridgecig.ui.paywall

import co.brevinb.fridgecig.Telemetry
import android.app.Activity
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AcUnit
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Insights
import androidx.compose.material.icons.filled.AttachMoney
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import co.brevinb.fridgecig.purchases.Plan
import co.brevinb.fridgecig.purchases.PurchaseService
import co.brevinb.fridgecig.ui.AppViewModel
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.theme.FcColors
import kotlinx.coroutines.launch

@Composable
fun PaywallScreen(state: UiState, vm: AppViewModel, onDismiss: () -> Unit) {
    val plans by vm.plans.collectAsStateWithLifecycle()
    var selected by remember { mutableStateOf<Plan?>(null) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val activity = LocalActivity.current

    val highlight = remember { Telemetry.takeHighlight() }

    LaunchedEffect(Unit) {
        if (!state.isPremium) Telemetry.paywallViewed(highlight)
        vm.loadPlans()
    }
    LaunchedEffect(plans) { if (selected == null) selected = plans.firstOrNull { it.kind == Plan.Kind.ANNUAL } ?: plans.firstOrNull() }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Column(Modifier.fillMaxSize().systemBarsPadding().verticalScroll(rememberScrollState()).padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Row(Modifier.fillMaxWidth()) {
                    Spacer(Modifier.weight(1f))
                    IconButton(onClick = onDismiss) { Icon(Icons.Filled.Close, "Close") }
                }
                if (state.isPremium) {
                    Text("You're Pro 🎉", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(8.dp))
                    Text("Spending, Deeper Stats, Monthly Recaps, the Ally Map, themes and card styles are unlocked, and you get 3 streak freezes every month. Thanks for supporting FridgeCig.",
                        textAlign = TextAlign.Center)
                    return@Column
                }

                Box(Modifier.size(88.dp).clip(CircleShape).background(Brush.linearGradient(listOf(FcColors.DietCokeRed, FcColors.DeepRed))),
                    contentAlignment = Alignment.Center) {
                    if (state.streak > 0) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Icon(Icons.Filled.LocalFireDepartment, null, tint = Color.White)
                            Text("${state.streak}", color = Color.White, fontWeight = FontWeight.Black)
                        }
                    } else Icon(Icons.Filled.LocalFireDepartment, null, tint = Color.White, modifier = Modifier.size(40.dp))
                }
                Spacer(Modifier.height(16.dp))
                Text("Go Pro", style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Black)
                Text(heroMessage(state), textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.height(24.dp))

                // Only what Android actually has. Copy matches iOS ProFeature.
                listOf(
                    Triple(Icons.Filled.AttachMoney, "Spending Tracker", "See what your habit costs: by week, month, year and drink.") to listOf(Color(0xFF34C759), Color(0xFF248A3D)),
                    Triple(Icons.Filled.Insights, "Deeper Stats", "Year heat map, your peak hours and days, monthly trends and caffeine.") to listOf(Color(0xFF5856D6), Color(0xFF007AFF)),
                    Triple(Icons.Filled.CalendarMonth, "Monthly Recaps", "A shareable recap card for every month.") to listOf(Color(0xFFFF9500), Color(0xFFFF2D55)),
                    Triple(Icons.Filled.Map, "Ally Map", "Filter the guide map to just allies or imposters, browse any city before a trip, and see every place you've reported.") to listOf(Color(0xFF30B0C7), Color(0xFF34C759)),
                    Triple(Icons.Filled.Palette, "Premium Themes", "Midnight, Neon, Forest and Sunset. Make the app yours.") to listOf(Color(0xFFAF52DE), Color(0xFFFF2D55)),
                    Triple(Icons.Filled.AutoAwesome, "Share Card Styles", "More looks for the drinks, weeks and badges you share.") to listOf(Color(0xFFFF2D55), Color(0xFFAF52DE)),
                    Triple(Icons.Filled.AcUnit, "Streak Freezes", "3 a month. They kick in on their own when you miss a day.") to listOf(Color(0xFF32ADE6), Color(0xFF007AFF)),
                ).forEachIndexed { i, (f, colors) ->
                    if (i > 0) Spacer(Modifier.height(12.dp))
                    Feature(f.first, f.second, f.third, colors)
                }
                Spacer(Modifier.height(24.dp))

                if (!vm.purchases.isAvailable) {
                    Text("Purchases aren't set up in this build.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else if (plans.isEmpty()) {
                    CircularProgressIndicator()
                } else {
                    plans.forEach { plan ->
                        PlanRow(plan, plan == selected, savings(plan, plans)) { selected = plan }
                        Spacer(Modifier.height(10.dp))
                    }
                }
                Spacer(Modifier.height(12.dp))
                Button(
                    onClick = {
                        val plan = selected ?: return@Button
                        val act = activity ?: return@Button
                        busy = true
                        scope.launch {
                            val name = plan.kind.name.lowercase() // monthly, annual, lifetime: same as iOS
                            Telemetry.purchaseStarted(name, plan.productID, highlight)
                            fun finished(result: String, reason: String? = null) =
                                Telemetry.purchaseFinished(result, name, plan.productID, highlight, reason)
                            when (val o = vm.purchase(act, plan)) {
                                PurchaseService.Outcome.Purchased -> {
                                    finished(if (vm.purchases.isPremium.value) "completed" else "pending")
                                    onDismiss()
                                }
                                PurchaseService.Outcome.Cancelled -> finished("cancelled")
                                is PurchaseService.Outcome.Failed -> {
                                    finished("failed", o.code)
                                    message = o.message
                                }
                            }
                            busy = false
                        }
                    },
                    enabled = selected != null && !busy,
                    colors = ButtonDefaults.buttonColors(containerColor = FcColors.DietCokeRed, contentColor = Color.White),
                    modifier = Modifier.fillMaxWidth().height(54.dp),
                    shape = RoundedCornerShape(16.dp),
                ) {
                    Text(
                        when {
                            busy -> "Working…"
                            selected?.freeTrial != null -> "Start free trial"
                            selected?.kind == Plan.Kind.LIFETIME -> "Buy once"
                            else -> "Continue"
                        },
                        fontWeight = FontWeight.Bold,
                    )
                }
                TextButton(onClick = {
                    busy = true
                    scope.launch {
                        val restored = vm.restore()
                        Telemetry.restoreFinished(restored.fold({ if (it) "restored" else "nothingFound" }, { "failed" }), highlight)
                        message = restored.fold(
                            onSuccess = { if (it) { onDismiss(); null } else "No active Pro purchase found for this Google account." },
                            onFailure = { it.message ?: "Restore failed." },
                        )
                        busy = false
                    }
                }, enabled = !busy) { Text("Restore purchases") }
                message?.let { Text(it, color = MaterialTheme.colorScheme.error, textAlign = TextAlign.Center) }
                Spacer(Modifier.height(8.dp))
                Text("Subscriptions renew automatically until cancelled in Google Play.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
            }
        }
    }
}

private fun heroMessage(state: UiState) = when {
    state.streak >= 7 -> "Your ${state.streak}-day streak deserves protection."
    state.streak > 0 -> "Don't let your streak slip away."
    state.stats.allTimeCount >= 10 -> "You've logged ${state.stats.allTimeCount} drinks. Level up your experience."
    else -> "Unlock the full FridgeCig experience."
}

private fun savings(plan: Plan, all: List<Plan>): String? {
    if (plan.kind == Plan.Kind.LIFETIME) return "One-time purchase"
    if (plan.kind != Plan.Kind.ANNUAL) return null
    val monthly = all.firstOrNull { it.kind == Plan.Kind.MONTHLY } ?: return null
    val yearlyAtMonthly = monthly.priceMicros * 12
    if (yearlyAtMonthly <= 0) return null
    val pct = ((yearlyAtMonthly - plan.priceMicros) * 100 / yearlyAtMonthly).toInt()
    return if (pct > 0) "Save $pct%" else null
}

@Composable
private fun Feature(icon: ImageVector, title: String, body: String, colors: List<Color>) {
    Surface(shape = RoundedCornerShape(18.dp), color = MaterialTheme.colorScheme.surfaceContainerLow, modifier = Modifier.fillMaxWidth()) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(44.dp).clip(RoundedCornerShape(12.dp)).background(Brush.linearGradient(colors)), contentAlignment = Alignment.Center) {
                Icon(icon, null, tint = Color.White)
            }
            Spacer(Modifier.width(14.dp))
            Column {
                Text(title, fontWeight = FontWeight.Bold)
                Text(body, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

@Composable
private fun PlanRow(plan: Plan, selected: Boolean, badge: String?, onClick: () -> Unit) {
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(16.dp),
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = BorderStroke(if (selected) 2.dp else 1.dp, if (selected) FcColors.DietCokeRed else MaterialTheme.colorScheme.outlineVariant),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(plan.kind.title, fontWeight = FontWeight.Bold)
                plan.freeTrial?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = FcColors.DietCokeRed) }
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(plan.price, fontWeight = FontWeight.Bold)
                badge?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = Color(0xFF34C759), fontWeight = FontWeight.Bold) }
            }
        }
    }
}
