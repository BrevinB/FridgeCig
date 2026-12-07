package co.brevinb.fridgecig.ui.statecans

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.model.StateCan
import co.brevinb.fridgecig.ui.AppViewModel
import co.brevinb.fridgecig.ui.UiState

private val Navy = Color(0xFF1F3A93)

/** America 250 mini-can collection. Logging a state's can collects it; tap to fix mistakes. */
@Composable
fun StateCansScreen(state: UiState, vm: AppViewModel) {
    var selected by remember { mutableStateOf<StateCan?>(null) }
    val collected = state.collectedStateCount
    LazyVerticalGrid(
        columns = GridCells.Adaptive(96.dp),
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        item(span = { GridItemSpan(maxLineSpan) }) {
            Column {
                Text("$collected of ${StateCan.all.size} collected", fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(8.dp))
                LinearProgressIndicator(progress = { collected / StateCan.all.size.toFloat() }, modifier = Modifier.fillMaxWidth().height(8.dp),
                    color = Navy)
                Spacer(Modifier.height(6.dp))
                Text("Log an America 250 mini can and pick its state to collect it. 26 earns Coast to Coast; all 52 earns Sea to Shining Sea.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        items(StateCan.all, key = { it.code }) { s ->
            val have = state.stateCans[s.code]?.isCollected == true
            Surface(
                onClick = { selected = s },
                shape = RoundedCornerShape(14.dp),
                color = if (have) Navy.copy(alpha = 0.12f) else MaterialTheme.colorScheme.surfaceContainerLow,
                border = if (have) BorderStroke(1.5.dp, Navy) else null,
            ) {
                Column(Modifier.padding(10.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(s.code, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Black,
                        color = if (have) Navy else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.5f))
                    Text(s.name, style = MaterialTheme.typography.labelSmall, textAlign = TextAlign.Center, maxLines = 1)
                }
            }
        }
    }

    selected?.let { s ->
        val have = state.stateCans[s.code]?.isCollected == true
        AlertDialog(
            onDismissRequest = { selected = null },
            title = { Text(s.name) },
            text = { Text("${s.symbol}\n\n" + if (have) "Collected." else "Not collected yet.") },
            confirmButton = {
                TextButton(onClick = { vm.toggleStateCan(s.code, !have); selected = null }) {
                    Text(if (have) "Mark not collected" else "Mark collected")
                }
            },
            dismissButton = { TextButton(onClick = { selected = null }) { Text("Close") } },
        )
    }
}
