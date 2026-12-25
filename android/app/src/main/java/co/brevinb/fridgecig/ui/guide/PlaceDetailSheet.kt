package co.brevinb.fridgecig.ui.guide

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Directions
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.FridgeCigApp
import co.brevinb.fridgecig.guide.DietPour
import co.brevinb.fridgecig.guide.GuideCandidate
import co.brevinb.fridgecig.guide.GuideService
import co.brevinb.fridgecig.guide.PlaceVerdict
import kotlinx.coroutines.launch

@Composable
fun VerdictChip(verdict: PlaceVerdict, fromChain: Boolean, modifier: Modifier = Modifier) {
    val color = Color(verdict.color)
    Row(
        modifier.clip(RoundedCornerShape(50)).background(color.copy(alpha = if (fromChain) 0.10f else 0.18f))
            .padding(horizontal = 8.dp, vertical = 3.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Spacer(Modifier.size(7.dp).clip(CircleShape).background(color.copy(alpha = if (fromChain) 0.55f else 1f)))
        Text(" ${verdict.title}${if (fromChain) " (usual)" else ""}", style = MaterialTheme.typography.labelMedium,
            fontWeight = FontWeight.SemiBold, color = color)
    }
}

/** A place: what it pours, the counts, and your report. Matches iOS PlaceDetailView. */
@OptIn(ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
fun PlaceDetailSheet(candidate: GuideCandidate, onDismiss: () -> Unit) {
    val guide = FridgeCigApp.instance.container.guide
    val nearby by guide.nearby.collectAsState()
    // Follow fresh counts after a report.
    val c = remember(candidate, nearby) { guide.resolve(candidate) }
    val (verdict, fromChain) = c.verdict
    val place = c.place
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var pour by remember { mutableStateOf<DietPour?>(place?.myPour) }
    var claimed by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    var saving by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Column {
                Text(c.name, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                c.address?.let { Text(it, color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
            VerdictChip(verdict, fromChain)
            if (fromChain) {
                val chain = c.chain
                Text(
                    buildString {
                        append(if (chain != null) "${chain.name} usually pours this. Nobody has checked this location yet." else "Nobody has checked this place yet.")
                        if (chain?.isLowConfidence == true) append(" We're less sure about this chain.")
                        chain?.note?.let { append(" $it") }
                    },
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (place != null && place.reportCount > 0) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    DietPour.entries.filter { place.count(it) > 0 }.forEach {
                        Text("${place.count(it)} ${it.shortTitle}", fontWeight = FontWeight.SemiBold)
                    }
                }
                if (place.imposterCount > 0) {
                    Text("🎭 ${place.imposterCount} said it was sold as Diet Coke", color = Color(PlaceVerdict.IMPOSTER.color))
                }
            }
            place?.myPour?.let { mine ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Your report: ${mine.title}", Modifier.weight(1f), fontWeight = FontWeight.Medium)
                    TextButton(onClick = {
                        scope.launch {
                            runCatching { guide.deleteMyReport(place.id, c.latitude, c.longitude) }
                                .onSuccess { message = "Report removed." }
                                .onFailure { message = GuideService.OFFLINE }
                        }
                    }) { Text("Remove") }
                }
            }
            OutlinedButton(onClick = {
                val uri = Uri.parse("geo:${c.latitude},${c.longitude}?q=${c.latitude},${c.longitude}(${Uri.encode(c.name)})")
                runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
            }, modifier = Modifier.fillMaxWidth()) {
                Icon(Icons.Filled.Directions, null)
                Text("  Directions")
            }

            Text("You ordered a Diet Coke. What did you get?", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            DietPour.entries.forEach { p ->
                val selected = pour == p
                Column(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                        .border(BorderStroke(if (selected) 2.dp else 1.dp, if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant), RoundedCornerShape(14.dp))
                        .clickable { pour = p }.padding(12.dp),
                ) {
                    Text(p.title, fontWeight = FontWeight.SemiBold)
                    Text(p.subtitle, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            if (pour != null && pour != DietPour.DIET_COKE) {
                Text("Did the menu or staff call it Diet Coke?", fontWeight = FontWeight.SemiBold)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(selected = claimed, onClick = { claimed = true }, label = { Text("Yes") })
                    FilterChip(selected = !claimed, onClick = { claimed = false }, label = { Text("No") })
                }
                Text("\"Yes\" flags it as an imposter so nobody else gets caught out.", style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            OutlinedTextField(note, { note = it.take(280) }, label = { Text("Add a note (optional)") }, modifier = Modifier.fillMaxWidth())
            message?.let { Text(it, color = MaterialTheme.colorScheme.primary) }
            Button(
                onClick = {
                    val p = pour ?: return@Button
                    saving = true
                    scope.launch {
                        runCatching { guide.submitReport(c, p, claimed, note) }
                            .onSuccess { message = "Thanks! Your report is in."; note = "" }
                            .onFailure { message = if (it.message?.contains("limit") == true) "You've hit today's report limit." else GuideService.OFFLINE }
                        saving = false
                    }
                },
                enabled = pour != null && !saving,
                modifier = Modifier.fillMaxWidth().height(50.dp),
            ) { Text("Save Report", fontWeight = FontWeight.Bold) }
            Spacer(Modifier.height(12.dp))
        }
    }
}
