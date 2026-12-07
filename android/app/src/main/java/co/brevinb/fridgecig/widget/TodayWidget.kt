package co.brevinb.fridgecig.widget

import android.content.Context
import android.widget.Toast
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.updateAll
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import co.brevinb.fridgecig.FridgeCigApp
import co.brevinb.fridgecig.MainActivity
import co.brevinb.fridgecig.R
import co.brevinb.fridgecig.logic.DrinkStats
import co.brevinb.fridgecig.logic.Streaks
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.Volume

/** Home-screen widget: today's count and streak, with a one-tap log button. */
class TodayWidget : GlanceAppWidget() {

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val container = (context.applicationContext as FridgeCigApp).container
        val initialEntries = container.drinks.snapshot()
        val initialSettings = container.settings.current()
        provideContent {
            // Observe rather than snapshot: Glance keeps this session alive after a
            // button tap, so a one-off read would show stale numbers.
            val entries by container.drinks.entries.collectAsState(initialEntries)
            val settings by container.settings.settings.collectAsState(initialSettings)
            val stats = DrinkStats.from(entries)
            val streak = Streaks.streakDays(entries, settings.usedFreezeDates)
            GlanceTheme {
                Content(stats.todayCount, Volume.day(stats.todayOunces, settings.usesMetric), streak, settings.defaultBrand)
            }
        }
    }

    @Composable
    private fun Content(count: Int, volume: String, streak: Int, brand: BeverageBrand) {
        val red = Color(brand.color)
        Column(
            modifier = GlanceModifier.fillMaxSize().cornerRadius(20.dp)
                .background(GlanceTheme.colors.widgetBackground).padding(14.dp)
                .clickable(actionStartActivity<MainActivity>()),
        ) {
            Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    "TODAY",
                    style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ColorProvider(red)),
                    modifier = GlanceModifier.defaultWeight(),
                )
                if (streak > 0) {
                    Text("🔥 $streak", style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Bold, color = ColorProvider(Color(0xFFFF9500))))
                }
            }
            Spacer(GlanceModifier.defaultWeight())
            Text("$count", style = TextStyle(fontSize = 44.sp, fontWeight = FontWeight.Bold, color = GlanceTheme.colors.onSurface))
            Text(
                "${if (count == 1) brand.shortName else brand.shortName + "s"} · $volume",
                style = TextStyle(fontSize = 12.sp, color = GlanceTheme.colors.onSurfaceVariant),
            )
            Spacer(GlanceModifier.height(8.dp))
            Box(
                modifier = GlanceModifier.fillMaxWidth().height(36.dp).cornerRadius(18.dp)
                    .background(ColorProvider(red)).clickable(actionRunCallback<QuickAddAction>()),
                contentAlignment = Alignment.Center,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Image(
                        provider = ImageProvider(R.drawable.ic_can),
                        contentDescription = null,
                        colorFilter = ColorFilter.tint(ColorProvider(Color.White)),
                        modifier = GlanceModifier.size(18.dp),
                    )
                    Spacer(GlanceModifier.width(4.dp))
                    Text("Log one", style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Bold, color = ColorProvider(Color.White)))
                }
            }
        }
    }

    companion object {
        suspend fun refresh(context: Context) {
            val manager = GlanceAppWidgetManager(context)
            if (manager.getGlanceIds(TodayWidget::class.java).isNotEmpty()) TodayWidget().updateAll(context)
        }
    }
}

/** Logs the person's most recent drink again, with the same validation as the app. */
class QuickAddAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val container = (context.applicationContext as FridgeCigApp).container
        val result = container.drinks.quickAdd()
        // A widget can't show an alert; a toast says why nothing changed (rate limit, duplicate).
        withContext(Dispatchers.Main) {
            Toast.makeText(
                context,
                if (result.isValid) "Logged one. Cheers!" else result.message ?: "Couldn't log that one.",
                Toast.LENGTH_SHORT,
            ).show()
        }
        TodayWidget.refresh(context)
    }
}

class TodayWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TodayWidget()
}
