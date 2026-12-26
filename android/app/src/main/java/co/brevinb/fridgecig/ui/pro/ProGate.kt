package co.brevinb.fridgecig.ui.pro

import co.brevinb.fridgecig.Telemetry
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.heightIn
import co.brevinb.fridgecig.ui.components.SectionCard
import co.brevinb.fridgecig.ui.theme.FcColors

/**
 * Shows Pro content to subscribers. Everyone else sees a blurred preview of the real
 * thing with an unlock button, so they know what they'd get. Matches iOS ProGate.
 */
@Composable
fun ProGate(isPremium: Boolean, title: String, feature: String, onUnlock: () -> Unit, content: @Composable () -> Unit) {
    if (isPremium) {
        content()
        return
    }
    // Tall enough for the unlock card even when the preview behind it is short.
    Box(Modifier.heightIn(min = 170.dp)) {
        // Blur needs Android 12; older phones get a heavy fade instead.
        Box(
            Modifier.clearAndSetSemantics { }
                .then(if (Build.VERSION.SDK_INT >= 31) Modifier.blur(8.dp) else Modifier.alpha(0.15f)),
        ) { content() }
        Box(Modifier.matchParentSize().clickable { Telemetry.proGateTapped(feature); onUnlock() }, contentAlignment = Alignment.Center) {
            Column(
                Modifier.clip(RoundedCornerShape(18.dp)).background(MaterialTheme.colorScheme.surface.copy(alpha = 0.92f)).padding(18.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(Icons.Filled.Lock, null)
                Text(title, fontWeight = FontWeight.Bold)
                Text(
                    "Unlock with Pro",
                    color = Color.White,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clip(RoundedCornerShape(50)).background(FcColors.DietCokeRed).padding(horizontal = 14.dp, vertical = 7.dp),
                )
            }
        }
    }
}

/** Card chrome for the Pro sections on Stats: icon + title, then content. */
@Composable
fun ProSectionCard(title: String, icon: ImageVector, tint: Color, content: @Composable () -> Unit) {
    SectionCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, tint = tint, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(8.dp))
            Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, modifier = Modifier.fillMaxWidth())
        }
        Spacer(Modifier.size(12.dp))
        content()
    }
}
