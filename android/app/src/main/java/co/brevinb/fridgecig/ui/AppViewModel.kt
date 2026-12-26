package co.brevinb.fridgecig.ui

import co.brevinb.fridgecig.Telemetry
import android.app.Activity
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import co.brevinb.fridgecig.FridgeCigApp
import co.brevinb.fridgecig.data.NewDrink
import co.brevinb.fridgecig.data.Settings
import co.brevinb.fridgecig.logic.DrinkStats
import co.brevinb.fridgecig.logic.EntryValidator
import co.brevinb.fridgecig.logic.Streaks
import co.brevinb.fridgecig.model.AppTheme
import co.brevinb.fridgecig.model.Badge
import co.brevinb.fridgecig.model.BadgeDefinitions
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.StateCanRecord
import co.brevinb.fridgecig.model.VolumeUnit
import co.brevinb.fridgecig.purchases.Plan
import co.brevinb.fridgecig.purchases.PurchaseService
import co.brevinb.fridgecig.logic.RegularCokeShame
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.time.Instant

data class UiState(
    val loaded: Boolean = false,
    /** Counted drinks (no Regular Coke): stats, streaks and badges. */
    val entries: List<DrinkEntry> = emptyList(),
    /** Every drink, Regular Coke included: History and Today's list. */
    val allEntries: List<DrinkEntry> = emptyList(),
    val settings: Settings = Settings(),
    val stats: DrinkStats = DrinkStats.from(emptyList()),
    val streak: Int = 0,
    val streakIncludesFreeze: Boolean = false,
    val unlockedBadges: Map<String, Long> = emptyMap(),
    val stateCans: Map<String, StateCanRecord> = emptyMap(),
    val isPremium: Boolean = false,
) {
    val metric: Boolean get() = settings.usesMetric
    val brand: BeverageBrand get() = settings.defaultBrand
    val mostRecent: DrinkEntry? get() = entries.firstOrNull()
    val strayCount: Int get() = allEntries.size - entries.size

    val allBadges: List<Badge>
        get() = BadgeDefinitions.all
            .map { b -> b.copy(unlockedAt = unlockedBadges[b.id]?.let(Instant::ofEpochMilli)) }
            .filter { !it.isSecret || it.isUnlocked }

    val collectedStateCount: Int get() = stateCans.values.count { it.isCollected }
}

class AppViewModel : ViewModel() {
    private val container = FridgeCigApp.instance.container
    private val drinks = container.drinks
    private val settingsRepo = container.settings
    val purchases: PurchaseService = container.purchases

    val badgeUnlocks = drinks.badgeUnlocks

    val state: StateFlow<UiState> = combine(
        drinks.allEntries,
        settingsRepo.settings,
        settingsRepo.unlockedBadges,
        settingsRepo.stateCans,
        purchases.isPremium,
    ) { all, settings, badges, cans, premium ->
        val entries = all.filter { it.brand.countsTowardStats }
        val streak = Streaks.streakDays(entries, settings.usedFreezeDates)
        UiState(
            loaded = true,
            entries = entries,
            allEntries = all,
            settings = settings,
            stats = DrinkStats.from(entries),
            streak = streak,
            streakIncludesFreeze = Streaks.streakIncludesFreeze(streak, settings.usedFreezeDates),
            unlockedBadges = badges,
            stateCans = cans,
            isPremium = premium,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), UiState())

    private val _plans = MutableStateFlow<List<Plan>>(emptyList())
    val plans: StateFlow<List<Plan>> = _plans.asStateFlow()

    init {
        viewModelScope.launch { purchases.refresh() }
    }

    private val _strayRoasts = MutableSharedFlow<String>(extraBufferCapacity = 1)
    /** What to say after someone logs a Regular Coke. */
    val strayRoasts: SharedFlow<String> = _strayRoasts

    /** `confess`: post a Regular Coke photo to the Global feed. Otherwise it never leaves the phone. */
    suspend fun addDrink(drink: NewDrink, confess: Boolean = false): Pair<EntryValidator.Result, DrinkEntry?> =
        drinks.addDrink(drink).also { (_, entry) ->
            if (entry != null) Telemetry.drinkLogged(entry, container.social.visibility(entry, confess), drinks.snapshot().size, source = "app")
            when {
                entry == null -> Unit
                entry.brand.isRegularCoke && confess && entry.photoFilename != null -> {
                    container.social.postDrink(entry, drinks.photoFile(entry.photoFilename))
                    _strayRoasts.tryEmit(RegularCokeShame.CONFESSED_LINE)
                }
                // Regular Coke stays between you and the fridge: no feed post.
                entry.brand.isRegularCoke ->
                    _strayRoasts.tryEmit(RegularCokeShame.roast(drinks.allSnapshot().count { it.brand.isRegularCoke }))
                else -> container.social.postDrink(entry, entry.photoFilename?.let(drinks::photoFile))
            }
        }

    fun update(entry: DrinkEntry) = viewModelScope.launch { drinks.update(entry) }
    fun delete(entry: DrinkEntry) = viewModelScope.launch {
        drinks.delete(entry)
        Telemetry.drinkDeleted()
        container.social.deleteDrinkPost(entry.id)
    }
    fun deleteAllData() = viewModelScope.launch {
        container.social.deleteAccount()
        drinks.deleteAll()
        settingsRepo.clearAll()
    }

    fun setBrand(brand: BeverageBrand) = viewModelScope.launch { settingsRepo.setBrand(brand) }
    fun setVolumeUnit(unit: VolumeUnit) = viewModelScope.launch { settingsRepo.setVolumeUnit(unit); drinks.afterChange() }
    fun setTheme(theme: AppTheme) = viewModelScope.launch { settingsRepo.setTheme(theme) }
    fun setPrices(prices: Map<String, Double>) = viewModelScope.launch { settingsRepo.setPrices(prices) }
    fun completeOnboarding(brand: BeverageBrand) = viewModelScope.launch {
        settingsRepo.setBrand(brand)
        settingsRepo.completeOnboarding()
    }
    fun setReminder(enabled: Boolean, minuteOfDay: Int) = viewModelScope.launch {
        settingsRepo.setReminder(enabled, minuteOfDay)
        drinks.afterChange()
    }
    fun markDrinkUpsellShown() = viewModelScope.launch { settingsRepo.markDrinkUpsellShown() }

    fun toggleStateCan(code: String, collected: Boolean) = viewModelScope.launch {
        if (collected) drinks.collectStateCan(code) else drinks.uncollectStateCan(code)
    }

    fun photoFile(name: String) = container.photos.file(name)

    // Purchases

    fun loadPlans() = viewModelScope.launch { _plans.value = purchases.plans() }

    suspend fun purchase(activity: Activity, plan: Plan): PurchaseService.Outcome {
        val outcome = purchases.purchase(activity, plan)
        if (outcome is PurchaseService.Outcome.Purchased) settingsRepo.grantMonthlyFreezesIfNeeded(true)
        return outcome
    }

    suspend fun restore() = purchases.restore().also {
        if (it.getOrNull() == true) settingsRepo.grantMonthlyFreezesIfNeeded(true)
    }
}
