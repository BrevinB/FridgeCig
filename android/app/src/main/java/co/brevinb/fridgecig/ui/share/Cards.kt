package co.brevinb.fridgecig.ui.share

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import co.brevinb.fridgecig.logic.MonthRecap
import co.brevinb.fridgecig.model.Badge
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.Volume
import co.brevinb.fridgecig.ui.components.BadgeMedallion
import co.brevinb.fridgecig.ui.components.FcIconView
import co.brevinb.fridgecig.ui.icon
import co.brevinb.fridgecig.ui.pro.YearHeatMap
import co.brevinb.fridgecig.ui.pro.hourLabel
import java.io.File
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.roundToInt

/** Looks for share cards. Classic is free; the rest come with Pro, like iOS share styles. */
enum class CardStyle(val title: String, val top: Color, val bottom: Color, val text: Color, val accent: Color, val isPro: Boolean) {
    CLASSIC("Classic", Color(0xFFE3172B), Color(0xFF8E0A16), Color.White, Color.White, false),
    MIDNIGHT("Midnight", Color(0xFF1B1F3B), Color(0xFF07080F), Color.White, Color(0xFFFF4D5E), true),
    SILVER("Silver", Color(0xFFF2F2F5), Color(0xFFC7C7CC), Color(0xFF1C1C1E), Color(0xFFE3172B), true),
    NEON("Neon", Color(0xFF2B0A3D), Color(0xFF0A0A12), Color.White, Color(0xFF39FF88), true),
}

/** Story-shaped card chrome: gradient, FridgeCig wordmark on top, a footer line at the bottom. */
@Composable
fun CardFrame(style: CardStyle, eyebrow: String, footer: String? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(style.top, style.bottom))).padding(28.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("FridgeCig", color = style.text, fontWeight = FontWeight.Black, fontSize = 20.sp)
            Spacer(Modifier.weight(1f))
            Text(eyebrow.uppercase(), color = style.text.copy(alpha = 0.75f), fontWeight = FontWeight.Bold, fontSize = 11.sp, letterSpacing = 1.5.sp)
        }
        Column(Modifier.weight(1f).fillMaxWidth(), verticalArrangement = Arrangement.Center, content = content)
        Text(footer ?: "Tracked with FridgeCig", color = style.text.copy(alpha = 0.7f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun BigNumber(value: String, unit: String, style: CardStyle) {
    Row(verticalAlignment = Alignment.Bottom) {
        Text(value, color = style.text, fontSize = 96.sp, fontWeight = FontWeight.Black, lineHeight = 96.sp)
        Text(" $unit", color = style.text.copy(alpha = 0.85f), fontSize = 26.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(bottom = 14.dp))
    }
}

@Composable
private fun StatGrid(items: List<Pair<String, String>>, style: CardStyle) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        items.chunked(2).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                row.forEach { (value, label) ->
                    Column(
                        Modifier.weight(1f).clip(RoundedCornerShape(16.dp)).background(style.text.copy(alpha = 0.1f)).padding(12.dp),
                    ) {
                        Text(value, color = style.text, fontSize = 22.sp, fontWeight = FontWeight.Black, maxLines = 1)
                        Text(label.uppercase(), color = style.text.copy(alpha = 0.7f), fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, maxLines = 1)
                    }
                }
                if (row.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

private fun shortName(brand: BeverageBrand?) = brand?.shortName ?: "DC"

// Monthly recap

@Composable
fun MonthRecapCard(recap: MonthRecap, entries: List<DrinkEntry>, metric: Boolean, style: CardStyle) {
    val name = recap.month.month.getDisplayName(TextStyle.FULL, Locale.getDefault())
    val drinkWord = shortName(recap.topBrand) + if (recap.drinks == 1) "" else "s"
    CardFrame(style, "${name} ${recap.month.year}", footer = "My month, wrapped · FridgeCig") {
        Text("My $name", color = style.text.copy(alpha = 0.85f), fontSize = 22.sp, fontWeight = FontWeight.Bold)
        BigNumber("${recap.drinks}", drinkWord, style)
        Spacer(Modifier.height(4.dp))
        val dayCounts = remember(entries, recap.month) {
            entries.filter { java.time.YearMonth.from(it.day()) == recap.month }.groupingBy { it.day() }.eachCount()
        }
        YearHeatMap(dayCounts, Modifier.fillMaxWidth().height(70.dp), weeks = 6, color = style.accent)
        Spacer(Modifier.height(16.dp))
        StatGrid(
            listOfNotNull(
                Volume.total(recap.ounces, metric) to "total",
                "${recap.daysLogged}/${recap.daysInPeriod}" to "days logged",
                "${recap.longestStreak} days" to "longest streak",
                (recap.topType?.displayName ?: "—") to "go-to",
                "${recap.caffeineMg.roundToInt()} mg" to "caffeine",
                (recap.peakHour?.let(::hourLabel) ?: "—") to "peak hour",
            ),
            style,
        )
    }
}

// Drink

@Composable
fun DrinkCard(entry: DrinkEntry, photo: File?, streak: Int, metric: Boolean, style: CardStyle) {
    val bitmap = remember(photo) { photo?.takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.absolutePath)?.asImageBitmap() } }
    val time = DateTimeFormatter.ofPattern("MMM d · h:mm a", Locale.getDefault()).format(entry.timestamp.atZone(ZoneId.systemDefault()))
    CardFrame(style, "Just logged", footer = time) {
        if (bitmap != null) {
            Image(bitmap, null, contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxWidth().height(300.dp).clip(RoundedCornerShape(24.dp)))
            Spacer(Modifier.height(18.dp))
        } else {
            Box(Modifier.size(120.dp).clip(CircleShape).background(style.text.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
                FcIconView(entry.type.icon, null, style.text, 64.dp)
            }
            Spacer(Modifier.height(22.dp))
        }
        Text(entry.brand.raw, color = style.text.copy(alpha = 0.85f), fontSize = 18.sp, fontWeight = FontWeight.Bold)
        Text(entry.type.displayName, color = style.text, fontSize = 40.sp, fontWeight = FontWeight.Black, lineHeight = 44.sp)
        entry.specialEdition?.let { Text(it.displayName, color = style.accent, fontSize = 16.sp, fontWeight = FontWeight.Bold) }
        entry.placeName?.let { Text("from $it", color = style.text.copy(alpha = 0.85f), fontSize = 16.sp) }
        entry.note?.let { Text("“$it”", color = style.text, fontSize = 16.sp, modifier = Modifier.padding(top = 8.dp)) }
        Spacer(Modifier.height(18.dp))
        StatGrid(
            listOfNotNull(
                Volume.drink(entry.ounces, metric) to "this one",
                if (streak > 0) "$streak 🔥" to "day streak" else null,
            ),
            style,
        )
    }
}

// Weekly recap

data class WeekRecap(val start: LocalDate, val drinks: Int, val ounces: Double, val daysLogged: Int, val topType: String?, val bestDay: String?, val change: Int?)

@Composable
fun WeekRecapCard(recap: WeekRecap, brand: BeverageBrand, streak: Int, metric: Boolean, style: CardStyle) {
    val range = DateTimeFormatter.ofPattern("MMM d", Locale.getDefault()).let { "${it.format(recap.start)} – ${it.format(recap.start.plusDays(6))}" }
    CardFrame(style, "Weekly recap", footer = range) {
        Text("My week in ${brand.shortName}s", color = style.text.copy(alpha = 0.85f), fontSize = 22.sp, fontWeight = FontWeight.Bold)
        BigNumber("${recap.drinks}", if (recap.drinks == 1) brand.shortName else "${brand.shortName}s", style)
        recap.change?.let {
            Text(
                when {
                    it > 0 -> "▲ $it more than last week"
                    it < 0 -> "▼ ${-it} fewer than last week"
                    else -> "Same as last week"
                },
                color = style.accent, fontWeight = FontWeight.Bold, fontSize = 16.sp,
            )
        }
        Spacer(Modifier.height(18.dp))
        StatGrid(
            listOfNotNull(
                Volume.total(recap.ounces, metric) to "total",
                "${recap.daysLogged}/7" to "days logged",
                (recap.topType ?: "—") to "go-to",
                (recap.bestDay ?: "—") to "best day",
                if (streak > 0) "$streak 🔥" to "day streak" else null,
            ),
            style,
        )
    }
}

// Badge / milestone

@Composable
fun BadgeCard(badge: Badge, description: String, style: CardStyle) {
    CardFrame(style, "Badge unlocked") {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.9f)).padding(10.dp)) {
                BadgeMedallion(badge.icon, Color(badge.rarity.color), true, 150.dp)
            }
            Spacer(Modifier.height(26.dp))
            Text(badge.title, color = style.text, fontSize = 36.sp, fontWeight = FontWeight.Black, textAlign = TextAlign.Center, lineHeight = 40.sp)
            Text(badge.rarity.displayName.uppercase(), color = style.accent, fontSize = 14.sp, fontWeight = FontWeight.Bold, letterSpacing = 2.sp)
            Spacer(Modifier.height(12.dp))
            Text(description, color = style.text.copy(alpha = 0.9f), fontSize = 18.sp, textAlign = TextAlign.Center)
        }
    }
}
