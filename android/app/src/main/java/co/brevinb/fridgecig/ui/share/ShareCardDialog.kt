package co.brevinb.fridgecig.ui.share

import co.brevinb.fridgecig.Telemetry
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch

/**
 * Full-screen preview of a share card with a style picker and a Share button.
 * The caption carries the invite link, so friends can add you from the post.
 */
@Composable
fun ShareCardDialog(
    title: String,
    fileName: String,
    caption: String,
    isPremium: Boolean,
    onShowPaywall: () -> Unit,
    onDismiss: () -> Unit,
    allStylesFree: Boolean = false,
    card: @Composable (CardStyle) -> Unit,
) {
    var style by remember { mutableStateOf(CardStyle.CLASSIC) }
    val layer = rememberGraphicsLayer()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Column(Modifier.fillMaxSize().systemBarsPadding().padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    IconButton(onClick = onDismiss) { Icon(Icons.Filled.Close, "Close") }
                }
                Column(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(22.dp))) {
                    CapturableCard(layer) { card(style) }
                }
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CardStyle.entries.forEach { s ->
                        val locked = s.isPro && !isPremium && !allStylesFree
                        FilterChip(
                            selected = s == style,
                            onClick = { if (locked) { Telemetry.proGateTapped("shareStyles"); onShowPaywall() } else style = s },
                            label = { Text(s.title) },
                            trailingIcon = if (locked) { { Icon(Icons.Filled.Lock, "Pro") } } else null,
                        )
                    }
                }
                Button(
                    onClick = {
                        busy = true
                        scope.launch {
                            runCatching { Sharing.shareImage(context, layer, fileName, caption) }
                            busy = false
                        }
                    },
                    enabled = !busy,
                    modifier = Modifier.fillMaxWidth().height(52.dp),
                ) {
                    Icon(Icons.Filled.Share, null)
                    Spacer(Modifier.padding(4.dp))
                    Text("Share", fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}
