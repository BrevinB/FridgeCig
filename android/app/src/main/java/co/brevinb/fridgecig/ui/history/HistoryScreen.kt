package co.brevinb.fridgecig.ui.history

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
fun HistoryScreen(state: UiState, vm: AppViewModel) {
    var editing by remember { mutableStateOf<DrinkEntry?>(null) }
    val byDay = state.entries.groupBy { it.day() }.toSortedMap(compareByDescending { it })
    val today = LocalDate.now()

    if (state.entries.isEmpty()) {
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
                    Text("${entries.size} · ${Volume.day(entries.totalOunces(), state.metric)}",
                        color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
                }
                entries.forEachIndexed { i, e ->
                    if (i > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.4f))
                    DrinkRow(e, state.metric, modifier = Modifier.clickable { editing = e })
                }
            }
        }
    }

    editing?.let { e ->
        EditEntryDialog(e, state.metric, onDismiss = { editing = null }, onSave = { vm.update(it); editing = null },
            onDelete = { vm.delete(e); editing = null })
    }
}

/** Edit note, rating and size, or delete. Matches iOS: type and time stay as logged. */
@Composable
fun EditEntryDialog(entry: DrinkEntry, metric: Boolean, onDismiss: () -> Unit, onSave: (DrinkEntry) -> Unit, onDelete: () -> Unit) {
    var note by remember { mutableStateOf(entry.note.orEmpty()) }
    var rating by remember { mutableStateOf(entry.rating) }
    var size by remember { mutableStateOf(Volume.inputText(entry.ounces, metric)) }
    var confirmDelete by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(entry.type.displayName) },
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
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val oz = Volume.ouncesFromInput(size, metric)?.coerceIn(1.0, 128.0)
                val custom = oz?.takeIf { kotlin.math.abs(it - entry.type.ounces) > 0.05 }
                onSave(entry.copy(note = note.trim().ifEmpty { null }, rating = rating, customOunces = custom))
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
