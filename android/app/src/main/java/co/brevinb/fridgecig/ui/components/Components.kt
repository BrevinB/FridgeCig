package co.brevinb.fridgecig.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.StateCan
import co.brevinb.fridgecig.model.Volume
import co.brevinb.fridgecig.ui.FcIcon
import co.brevinb.fridgecig.ui.icon
import co.brevinb.fridgecig.ui.symbolIcon
import co.brevinb.fridgecig.ui.theme.composeColor
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Composable
fun FcIconView(icon: FcIcon, contentDescription: String?, tint: Color, size: Dp = 24.dp, modifier: Modifier = Modifier) {
    when (icon) {
        is FcIcon.Drawable -> Icon(painterResource(icon.res), contentDescription, modifier.size(size), tint = tint)
        is FcIcon.Vector -> Icon(icon.vector, contentDescription, modifier.size(size), tint = tint)
    }
}

/** White/dark rounded card used for sections throughout the app. */
@Composable
fun SectionCard(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(20.dp),
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        tonalElevation = 1.dp,
        shadowElevation = 1.dp,
    ) {
        Column(Modifier.padding(16.dp), content = content)
    }
}

@Composable
fun SectionHeader(title: String, modifier: Modifier = Modifier, trailing: @Composable (() -> Unit)? = null) {
    Row(modifier.fillMaxWidth().padding(bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(
            title.uppercase(),
            style = MaterialTheme.typography.labelMedium,
            fontWeight = FontWeight.Bold,
            letterSpacing = 1.5.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.weight(1f),
        )
        trailing?.invoke()
    }
}

private val timeFormat = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)
private val dateTimeFormat = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)

/** One logged drink: icon, name, details, size. */
@Composable
fun DrinkRow(entry: DrinkEntry, metric: Boolean, showDate: Boolean = false, modifier: Modifier = Modifier) {
    val brandColor = entry.brand.composeColor()
    Row(modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(44.dp).clip(CircleShape).background(brandColor.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center,
        ) {
            FcIconView(entry.type.icon, null, brandColor, 26.dp)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(entry.type.displayName, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
            val details = buildList {
                add(if (entry.brand.isRegularCoke) "Regular Coke · didn't count" else entry.brand.shortName)
                entry.specialEdition?.let { add(it.displayName) }
                entry.stateCode?.let { code -> StateCan.byCode[code]?.let { add(it.name) } }
            }.joinToString(" · ")
            Text(details, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            entry.note?.let {
                Text("“$it”", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(Volume.drink(entry.ounces, metric), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
            val zoned = entry.timestamp.atZone(ZoneId.systemDefault())
            Text(
                if (showDate) dateTimeFormat.format(zoned) else timeFormat.format(zoned),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            entry.rating?.let { r ->
                Row {
                    repeat(r.value) {
                        Icon(Icons.Filled.Star, null, Modifier.size(10.dp), tint = Color(r.color))
                    }
                }
            }
        }
    }
}

@Composable
fun BadgeMedallion(iconName: String, color: Color, unlocked: Boolean, size: Dp = 56.dp) {
    Box(
        Modifier.size(size).clip(CircleShape)
            .background(
                if (unlocked) androidx.compose.ui.graphics.Brush.linearGradient(listOf(color, color.copy(alpha = 0.75f)))
                else androidx.compose.ui.graphics.SolidColor(MaterialTheme.colorScheme.surfaceContainerHigh),
            ),
        contentAlignment = Alignment.Center,
    ) {
        // Earned: solid rarity colour, white glyph. Locked: faded glyph on grey.
        Icon(
            symbolIcon(iconName), null, Modifier.size(size * 0.5f),
            tint = if (unlocked) Color.White else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.35f),
        )
    }
}

@Composable
fun ProPill() {
    Text(
        "PRO",
        color = Color.White,
        fontSize = 9.sp,
        fontWeight = FontWeight.Bold,
        modifier = Modifier.clip(RoundedCornerShape(50)).background(Color(0xFFFF9500)).padding(horizontal = 6.dp, vertical = 2.dp),
    )
}

@Composable
fun StatTile(value: String, label: String, modifier: Modifier = Modifier, accent: Color = MaterialTheme.colorScheme.primary) {
    Surface(modifier, shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLow, shadowElevation = 1.dp) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(value, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, color = accent, maxLines = 1)
            Text(label.uppercase(), style = MaterialTheme.typography.labelSmall, letterSpacing = 1.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
        }
    }
}
