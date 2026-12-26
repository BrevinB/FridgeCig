package co.brevinb.fridgecig

import co.brevinb.fridgecig.model.BadgeDefinitions
import android.content.Context
import co.brevinb.fridgecig.data.DrinkDatabase
import co.brevinb.fridgecig.data.DrinkRepository
import co.brevinb.fridgecig.data.PhotoStorage
import co.brevinb.fridgecig.data.SettingsRepository
import co.brevinb.fridgecig.logic.DrinkStats
import co.brevinb.fridgecig.logic.Streaks
import co.brevinb.fridgecig.social.SocialService
import co.brevinb.fridgecig.social.SocialStats
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import co.brevinb.fridgecig.notifications.StreakReminders
import co.brevinb.fridgecig.purchases.PurchaseService
import co.brevinb.fridgecig.widget.TodayWidget
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.Dispatchers

/** Hand-rolled dependency container; the app is small enough not to need Hilt. */
class AppContainer(context: Context) {
    private val appContext = context.applicationContext
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    val database = DrinkDatabase.create(appContext)
    val settings = SettingsRepository(appContext)
    val photos = PhotoStorage(appContext)
    val reminders = StreakReminders(appContext)
    val purchases = PurchaseService(appContext)
    val social = SocialService(appContext, scope)
    val guide = co.brevinb.fridgecig.guide.GuideService(social)

    val drinks: DrinkRepository = DrinkRepository(
        dao = database.drinkEntryDao(),
        settings = settings,
        photos = photos,
        onEntriesChanged = {
            TodayWidget.refresh(appContext)
            reminders.reschedule(drinks.snapshot(), settings.current())
            val stats = socialStats()
            social.scheduleMirror(stats)
            social.postStreakIfMilestone(stats.streak)
        },
    )

    init {
        scope.launch {
            drinks.badgeUnlocks.collect {
                Telemetry.badgeUnlocked(it)
                if (!it.isSecret) social.postBadge(it)
            }
        }
        scope.launch { social.friends.collect { if (it.isNotEmpty()) drinks.checkFriendBadges(it.size) } }
    }

    /** Leaderboard numbers for the Supabase profile. */
    suspend fun socialStats(): SocialStats {
        val entries = drinks.snapshot()
        val s = settings.current()
        val stats = DrinkStats.from(entries)
        return SocialStats(
            streak = Streaks.streakDays(entries, s.usedFreezeDates),
            weekCount = stats.weekCount,
            weekOunces = stats.weekOunces,
            monthCount = stats.monthCount,
            monthOunces = stats.monthOunces,
            allTimeCount = stats.allTimeCount,
            allTimeOunces = stats.allTimeOunces,
            badgeIds = settings.unlockedBadges.first().keys.filter { it != BadgeDefinitions.RELAPSE_ID }.sorted(),
        )
    }
}
