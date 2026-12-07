package co.brevinb.fridgecig

import android.app.Application
import co.brevinb.fridgecig.logic.Streaks
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

class FridgeCigApp : Application() {
    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        instance = this
        container = AppContainer(this)
        container.purchases.configure(BuildConfig.REVENUECAT_API_KEY)
        container.reminders.createChannel()

        container.scope.launch {
            val c = container
            c.settings.incrementLaunchCount()
            val isPremium = c.purchases.isPremium.first()
            c.settings.grantMonthlyFreezesIfNeeded(isPremium)
            // Spend a freeze on yesterday if that's the only thing between the person and a broken streak.
            val s = c.settings.current()
            Streaks.freezeToAutoUse(c.drinks.snapshot(), s.usedFreezeDates, s.streakFreezeCount)
                ?.let { c.settings.useFreeze(it) }
            c.drinks.afterChange()
        }
    }

    companion object {
        lateinit var instance: FridgeCigApp
            private set
    }
}
