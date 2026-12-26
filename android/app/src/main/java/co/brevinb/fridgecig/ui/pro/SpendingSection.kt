package co.brevinb.fridgecig.ui.pro

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AttachMoney
import androidx.compose.material.icons.filled.Sell
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.brevinb.fridgecig.logic.Pricing
import co.brevinb.fridgecig.logic.SpendingPeriod
import co.brevinb.fridgecig.logic.SpendingSummary
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.ui.AppViewModel
import co.brevinb.fridgecig.ui.UiState
import java.util.Locale

val SpendingGreen = Color(0xFF34C759)

/** Stats → Spending. Pro sees the numbers; everyone else sees them blurred. */
@Composable
fun SpendingSection(state: UiState, vm: AppViewModel, onShowPaywall: () -> Unit) {
    var showPrices by remember { mutableStateOf(false) }
    ProSectionCard("Spending", Icons.Filled.AttachMoney, SpendingGreen) {
        ProGate(state.isPremium, "Spending Tracker", "spending", onShowPaywall) {
            if (state.settings.prices.isNotEmpty() || state.entries.any { it.price != null }) {
                SpendingSummaryView(state) { showPrices = true }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("What does your habit cost?", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    Text("Set a price for the drinks you usually get. Every drink you've already logged counts, so your totals show up right away.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(
                        onClick = { showPrices = true },
                        colors = ButtonDefaults.buttonColors(containerColor = SpendingGreen, contentColor = Color.White),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Icon(Icons.Filled.Sell, null)
                        Text("Set Prices", Modifier.padding(start = 8.dp), fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        }
    }
    if (showPrices) DrinkPricesDialog(state, vm) { showPrices = false }
}

@Composable
private fun SpendingSummaryView(state: UiState, onEditPrices: () -> Unit) {
    var period by rememberSaveable { mutableStateOf(SpendingPeriod.MONTH) }
    val spending = SpendingSummary.from(SpendingSummary.entries(state.entries, period), state.settings.prices)
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
            SpendingPeriod.entries.forEachIndexed { i, p ->
                SegmentedButton(
                    selected = p == period,
                    onClick = { period = p },
                    shape = SegmentedButtonDefaults.itemShape(i, SpendingPeriod.entries.size),
                    icon = {},
                ) { Text(p.title, maxLines = 1, fontSize = 12.sp) }
            }
        }
        Column {
            Text(Pricing.format(spending.total), color = SpendingGreen, fontSize = 40.sp, fontWeight = FontWeight.Black)
            spending.averagePerDrink?.let {
                Text("${spending.pricedCount} drinks · ${Pricing.format(it)} each on average",
                    color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
            }
        }
        spending.byType.take(4).forEach { row ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(row.type.displayName, Modifier.weight(1f))
                Text("${row.count}×", color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.labelMedium)
                Text(Pricing.format(row.total), fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(start = 8.dp))
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (spending.unpricedCount > 0) {
                Text("${spending.unpricedCount} drinks have no price yet", style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
            } else Row(Modifier.weight(1f)) {}
            TextButton(onClick = onEditPrices) { Text("Edit Prices", color = SpendingGreen, fontWeight = FontWeight.SemiBold) }
        }
    }
}

/** Default price per drink type. Types the person actually logs come first. */
@Composable
fun DrinkPricesDialog(state: UiState, vm: AppViewModel, onDismiss: () -> Unit) {
    val counts = remember(state.entries) { state.entries.groupingBy { it.type }.eachCount() }
    val byUse = remember(counts) { DrinkType.entries.sortedByDescending { counts[it] ?: 0 } }
    val used = byUse.filter { (counts[it] ?: 0) > 0 }
    var showAll by remember { mutableStateOf(used.isEmpty()) }
    val texts = remember {
        mutableStateMapOf<String, String>().apply {
            state.settings.prices.forEach { (k, v) -> put(k, String.format(Locale.getDefault(), "%.2f", v)) }
        }
    }
    val shown = if (showAll) byUse else used
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Prices") },
        text = {
            LazyColumn(Modifier.heightIn(max = 420.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                item {
                    Text(if (showAll || used.isEmpty()) "Default price" else "Drinks you log",
                        style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                items(shown, key = { it.raw }) { type ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(type.displayName, Modifier.weight(1f))
                        OutlinedTextField(
                            value = texts[type.raw].orEmpty(),
                            onValueChange = { texts[type.raw] = it.filter { c -> c.isDigit() || c == '.' || c == ',' }.take(7) },
                            placeholder = { Text("Price") },
                            singleLine = true,
                            textStyle = MaterialTheme.typography.bodyMedium.copy(textAlign = TextAlign.End),
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                            modifier = Modifier.width(110.dp),
                        )
                    }
                }
                if (!showAll && used.isNotEmpty() && used.size < DrinkType.entries.size) {
                    item { TextButton(onClick = { showAll = true }) { Text("Show All Drink Types") } }
                }
                item {
                    Text("Drinks without their own price use these, including ones you've already logged. To price a single drink, add a price when you log it.",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                vm.setPrices(texts.mapNotNull { (k, v) -> Pricing.parse(v)?.let { k to it } }.toMap())
                onDismiss()
            }) { Text("Done") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}
