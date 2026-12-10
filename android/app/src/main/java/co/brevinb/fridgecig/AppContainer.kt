package co.brevinb.fridgecig

import android.content.Context
import co.brevinb.fridgecig.data.DrinkDatabase
import co.brevinb.fridgecig.data.DrinkRepository
import co.brevinb.fridgecig.data.PhotoStorage
import co.brevinb.fridgecig.data.SettingsRepository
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

    val drinks: DrinkRepository = DrinkRepository(
        dao = database.drinkEntryDao(),
        settings = settings,
        photos = photos,
        onEntriesChanged = {
            TodayWidget.refresh(appContext)
            reminders.reschedule(drinks.snapshot(), settings.current())
        },
    )
}
