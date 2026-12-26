package co.brevinb.fridgecig.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.core.stringSetPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import co.brevinb.fridgecig.model.AppTheme
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.StateCanRecord
import co.brevinb.fridgecig.model.VolumeUnit
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.serialization.json.Json
import java.time.LocalDate
import java.time.YearMonth

private val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "settings")

data class Settings(
    val defaultBrand: BeverageBrand = BeverageBrand.DIET_COKE,
    val volumeUnit: VolumeUnit = VolumeUnit.AUTOMATIC,
    val theme: AppTheme = AppTheme.CLASSIC,
    val hasCompletedOnboarding: Boolean = false,
    val streakFreezeCount: Int = 0,
    val usedFreezeDates: Set<String> = emptySet(),
    val reminderEnabled: Boolean = false,
    /** Minutes after midnight. Default 7pm. */
    val reminderMinuteOfDay: Int = 19 * 60,
    val upsellDrinkTriggerShown: Boolean = false,
    val lastUpsellDay: String? = null,
    /** Default price per drink type (iOS raw value -> amount), for Spending. */
    val prices: Map<String, Double> = emptyMap(),
) {
    val usesMetric: Boolean get() = volumeUnit.usesMetric()
    val canShowUpsellToday: Boolean get() = lastUpsellDay != LocalDate.now().toString()
}

/** Preferences, unlocked badges and state cans. Key names follow iOS where one exists. */
class SettingsRepository(private val context: Context) {
    private object Keys {
        val brand = stringPreferencesKey("defaultBeverageBrand")
        val volumeUnit = stringPreferencesKey("volumeUnit")
        val theme = stringPreferencesKey("selectedTheme")
        val onboarding = booleanPreferencesKey("hasCompletedOnboarding")
        val freezeCount = intPreferencesKey("streakFreezeCount")
        val usedFreezeDates = stringSetPreferencesKey("usedFreezeDates")
        val lastFreezeGrantMonth = stringPreferencesKey("lastFreezeGrantMonth")
        val reminderEnabled = booleanPreferencesKey("reminderEnabled")
        val reminderMinute = intPreferencesKey("reminderMinuteOfDay")
        val upsellDrinkShown = booleanPreferencesKey("upsellDrinkTriggerShown")
        val lastUpsellDay = stringPreferencesKey("lastUpsellDay")
        val unlockedBadges = stringPreferencesKey("UnlockedBadges")
        val stateCans = stringPreferencesKey("StateCanRecords")
        val launchCount = longPreferencesKey("appLaunchCount")
        val prices = stringPreferencesKey("drinkTypePrices")
    }

    private val json = Json { ignoreUnknownKeys = true }
    private val store get() = context.dataStore

    val settings: Flow<Settings> = store.data.map { p ->
        Settings(
            defaultBrand = BeverageBrand.fromRaw(p[Keys.brand]),
            volumeUnit = VolumeUnit.fromRaw(p[Keys.volumeUnit]),
            theme = AppTheme.fromRaw(p[Keys.theme]),
            hasCompletedOnboarding = p[Keys.onboarding] ?: false,
            streakFreezeCount = p[Keys.freezeCount] ?: 0,
            usedFreezeDates = p[Keys.usedFreezeDates] ?: emptySet(),
            reminderEnabled = p[Keys.reminderEnabled] ?: false,
            reminderMinuteOfDay = p[Keys.reminderMinute] ?: (19 * 60),
            upsellDrinkTriggerShown = p[Keys.upsellDrinkShown] ?: false,
            lastUpsellDay = p[Keys.lastUpsellDay],
            prices = p[Keys.prices]?.let { runCatching { json.decodeFromString<Map<String, Double>>(it) }.getOrNull() } ?: emptyMap(),
        )
    }

    suspend fun current(): Settings = settings.first()

    suspend fun setBrand(brand: BeverageBrand) = store.edit { it[Keys.brand] = brand.raw }
    suspend fun setVolumeUnit(unit: VolumeUnit) = store.edit { it[Keys.volumeUnit] = unit.raw }
    suspend fun setTheme(theme: AppTheme) = store.edit { it[Keys.theme] = theme.raw }
    suspend fun completeOnboarding() = store.edit { it[Keys.onboarding] = true }
    suspend fun setReminder(enabled: Boolean, minuteOfDay: Int) = store.edit {
        it[Keys.reminderEnabled] = enabled
        it[Keys.reminderMinute] = minuteOfDay
    }
    suspend fun markDrinkUpsellShown() = store.edit {
        it[Keys.upsellDrinkShown] = true
        it[Keys.lastUpsellDay] = LocalDate.now().toString()
    }
    /** Counts one app open and returns the new total. */
    suspend fun incrementLaunchCount(): Long =
        store.edit { it[Keys.launchCount] = (it[Keys.launchCount] ?: 0) + 1 }[Keys.launchCount] ?: 1

    // Streak freezes

    /** Pro gets three freezes a month, capped at six banked. */
    suspend fun grantMonthlyFreezesIfNeeded(isPremium: Boolean) {
        if (!isPremium) return
        val month = YearMonth.now().toString()
        store.edit {
            if (it[Keys.lastFreezeGrantMonth] != month) {
                it[Keys.freezeCount] = minOf((it[Keys.freezeCount] ?: 0) + 3, 6)
                it[Keys.lastFreezeGrantMonth] = month
            }
        }
    }

    suspend fun useFreeze(dateKey: String): Boolean {
        var used = false
        store.edit {
            val count = it[Keys.freezeCount] ?: 0
            val dates = it[Keys.usedFreezeDates] ?: emptySet()
            if (count > 0 && dateKey !in dates) {
                it[Keys.freezeCount] = count - 1
                it[Keys.usedFreezeDates] = dates + dateKey
                used = true
            }
        }
        return used
    }

    // Badges: id -> unlock time (epoch ms)

    val unlockedBadges: Flow<Map<String, Long>> = store.data.map { p ->
        p[Keys.unlockedBadges]?.let { runCatching { json.decodeFromString<Map<String, Long>>(it) }.getOrNull() }
            ?: emptyMap()
    }

    /** Adds any not-yet-unlocked ids. Returns the newly unlocked ones. */
    suspend fun unlockBadges(ids: Collection<String>, atEpochMs: Long = System.currentTimeMillis()): List<String> {
        val newly = mutableListOf<String>()
        store.edit { p ->
            val current = p[Keys.unlockedBadges]
                ?.let { runCatching { json.decodeFromString<Map<String, Long>>(it) }.getOrNull() }
                ?: emptyMap()
            val added = ids.filter { it !in current }
            if (added.isNotEmpty()) {
                newly += added
                p[Keys.unlockedBadges] = json.encodeToString(current + added.associateWith { atEpochMs })
            }
        }
        return newly
    }

    // America 250 state cans

    val stateCans: Flow<Map<String, StateCanRecord>> = store.data.map { p ->
        p[Keys.stateCans]?.let { runCatching { json.decodeFromString<Map<String, StateCanRecord>>(it) }.getOrNull() }
            ?: emptyMap()
    }

    suspend fun updateStateCan(code: String, transform: (StateCanRecord?) -> StateCanRecord) {
        store.edit { p ->
            val current = p[Keys.stateCans]
                ?.let { runCatching { json.decodeFromString<Map<String, StateCanRecord>>(it) }.getOrNull() }
                ?: emptyMap()
            p[Keys.stateCans] = json.encodeToString(current + (code to transform(current[code])))
        }
    }

    // Default price per drink type (iOS raw value -> amount), for Spending.

    val prices: Flow<Map<String, Double>> = store.data.map { p ->
        p[Keys.prices]?.let { runCatching { json.decodeFromString<Map<String, Double>>(it) }.getOrNull() } ?: emptyMap()
    }

    suspend fun setPrices(prices: Map<String, Double>) = store.edit {
        it[Keys.prices] = json.encodeToString(prices.filterValues { v -> v > 0 })
    }

    suspend fun clearAll() = store.edit { it.clear() }
}
