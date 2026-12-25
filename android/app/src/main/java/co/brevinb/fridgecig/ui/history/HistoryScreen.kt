package co.brevinb.fridgecig.ui.history

import androidx.compose.material.icons.filled.Share

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkRating
import co.brevinb.fridgecig.model.Volume
import co.brevinb.fridgecig.model.totalOunces
import co.brevinb.fridgecig.ui.AppViewModel
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.DrinkRow
import co.brevinb.fridgecig.ui.components.SectionCard
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Composable
fun HistoryScreen(state: UiState, vm: AppViewModel, onShowPaywall: () -> Unit = {}) {
    var editing by remember { mutableStateOf<DrinkEntry?>(null) }
    val byDay = state.allEntries.groupBy { it.day() }.toSortedMap(compareByDescending { it })
    val today = LocalDate.now()

    if (state.allEntries.isEmpty()) {
        Text("No drinks yet. Everything you log shows up here.", Modifier.padding(24.dp),
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        return
    }
    LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        items(byDay.entries.toList(), key = { it.key.toString() }) { (day, entries) ->
            SectionCard {
                Row(Modifier.fillMaxWidth().padding(bottom = 4.dp)) {
                    val label = when (day) {
                        today -> "Today"
                        today.minusDays(1) -> "Yesterday"
                        else -> DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).format(day)
                    }
                    Text(label, Modifier.weight(1f), fontWeight = FontWeight.Bold)
                    val counted = entries.filter { it.brand.countsTowardStats }
                    Text("${counted.size} · ${Volume.day(counted.totalOunces(), state.metric)}",
                        color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                }
                entries.forEachIndexed { i, e ->
                    if (i > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.4f))
                    DrinkRow(e, state.metric, modifier = Modifier.clickable { editing = e })
                }
            }
        }
    }

    editing?.let { e -> EntryEditor(state, vm, e, onClose = { editing = null }, onShowPaywall = onShowPaywall) }
}

/** Edit a drink, or share it as a card. Used by History and Today. */
@Composable
fun EntryEditor(state: UiState, vm: AppViewModel, entry: DrinkEntry, onClose: () -> Unit, onShowPaywall: () -> Unit) {
    var sharing by remember { mutableStateOf(false) }
    if (sharing) {
        co.brevinb.fridgecig.ui.share.ShareCardDialog(
            title = "Share Drink",
            fileName = "fridgecig-drink-${entry.id.take(8)}",
            caption = co.brevinb.fridgecig.ui.share.Sharing.caption(
                if (entry.brand.isRegularCoke) "I strayed. A Regular Coke. Tracked with FridgeCig."
                else "${entry.type.displayName} ${entry.brand.shortName}, tracked with FridgeCig."),
            isPremium = state.isPremium,
            onShowPaywall = onShowPaywall,
            onDismiss = { sharing = false; onClose() },
        ) { style ->
            co.brevinb.fridgecig.ui.share.DrinkCard(entry, entry.photoFilename?.let(vm::photoFile), state.streak, state.metric, style)
        }
        return
    }
    EditEntryDialog(
        entry, state.metric, isPremium = state.isPremium,
        onDismiss = onClose, onSave = { vm.update(it); onClose() },
        onDelete = { vm.delete(entry); onClose() },
        onShare = { sharing = true },
    )
}

/** Edit note, rating and size, or delete. Matches iOS: type and time stay as logged. */
@Composable
fun EditEntryDialog(
    entry: DrinkEntry,
    metric: Boolean,
    onDismiss: () -> Unit,
    onSave: (DrinkEntry) -> Unit,
    onDelete: () -> Unit,
    isPremium: Boolean = false,
    onShare: (() -> Unit)? = null,
) {
    var note by remember { mutableStateOf(entry.note.orEmpty()) }
    var priceText by remember { mutableStateOf(entry.price?.let { String.format(java.util.Locale.getDefault(), "%.2f", it) }.orEmpty()) }
    var rating by remember { mutableStateOf(entry.rating) }
    var size by remember { mutableStateOf(Volume.inputText(entry.ounces, metric)) }
    var confirmDelete by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                Text(entry.type.displayName, Modifier.weight(1f))
                if (onShare != null) {
                    androidx.compose.material3.IconButton(onClick = onShare) {
                        androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Filled.Share, "Share drink")
                    }
                }
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(note, { note = it.take(140) }, label = { Text("Note") }, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(
                    size, { size = it.filter { c -> c.isDigit() || c == '.' || c == ',' }.take(6) },
                    label = { Text("Size") }, suffix = { Text(Volume.inputUnit(metric)) },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Text("Rating", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    DrinkRating.entries.forEach { r ->
                        FilterChip(selected = rating == r, onClick = { rating = if (rating == r) null else r },
                            label = { Text("${r.value}") })
                    }
                }
                rating?.let { Text(it.displayName, color = Color(it.color), fontWeight = FontWeight.SemiBold) }
                // Spending is Pro, so per-drink prices are too.
                if (isPremium) {
                    OutlinedTextField(
                        priceText, { priceText = it.filter { c -> c.isDigit() || c == '.' || c == ',' }.take(7) },
                        label = { Text("Price") }, placeholder = { Text("Uses your default") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                entry.placeName?.let { Text("From $it", color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val oz = Volume.ouncesFromInput(size, metric)?.coerceIn(1.0, 128.0)
                val custom = oz?.takeIf { kotlin.math.abs(it - entry.type.ounces) > 0.05 }
                val price = if (isPremium) co.brevinb.fridgecig.logic.Pricing.parse(priceText) else entry.price
                onSave(entry.copy(note = note.trim().ifEmpty { null }, rating = rating, customOunces = custom, price = price))
            }) { Text("Save") }
        },
        dismissButton = {
            TextButton(onClick = { confirmDelete = true }) { Text("Delete", color = MaterialTheme.colorScheme.error) }
        },
    )

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Delete this drink?") },
            text = { Text("It'll come out of your history, stats and streak.") },
            confirmButton = { TextButton(onClick = onDelete) { Text("Delete", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Cancel") } },
        )
    }
}
