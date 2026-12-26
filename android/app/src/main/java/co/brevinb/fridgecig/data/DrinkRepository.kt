package co.brevinb.fridgecig.data

import co.brevinb.fridgecig.Telemetry
import android.net.Uri
import co.brevinb.fridgecig.logic.BadgeEngine
import co.brevinb.fridgecig.logic.EntryValidator
import co.brevinb.fridgecig.logic.Streaks
import co.brevinb.fridgecig.model.Badge
import co.brevinb.fridgecig.model.BadgeDefinitions
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkRating
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.SpecialEdition
import co.brevinb.fridgecig.model.StateCanRecord
import co.brevinb.fridgecig.model.isStateCanEligible
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import java.time.Instant

/** What the add-drink form submits. */
data class NewDrink(
    val type: DrinkType,
    val brand: BeverageBrand,
    val timestamp: Instant = Instant.now(),
    val note: String? = null,
    val specialEdition: SpecialEdition? = null,
    val customOunces: Double? = null,
    val rating: DrinkRating? = null,
    val photo: Uri? = null,
    val stateCode: String? = null,
    val price: Double? = null,
    val placeName: String? = null,
)

/**
 * Owns drink history and everything that follows from a change to it: badges,
 * state-can collection, the widget and the streak reminder.
 */
class DrinkRepository(
    private val dao: DrinkEntryDao,
    private val settings: SettingsRepository,
    private val photos: PhotoStorage,
    private val onEntriesChanged: suspend () -> Unit,
) {
    /** Every drink, Regular Coke included: for History and Today's list. */
    val allEntries: Flow<List<DrinkEntry>> = dao.observeAll().map { rows -> rows.mapNotNull { it.toModel() } }

    /** Drinks that count. Regular Coke never touches stats, streaks, badges or the leaderboard. */
    val entries: Flow<List<DrinkEntry>> = allEntries.map { all -> all.filter { it.brand.countsTowardStats } }

    private val _badgeUnlocks = MutableSharedFlow<Badge>(extraBufferCapacity = 16)
    /** Badges unlocked by the person's latest action, for the celebration toast. */
    val badgeUnlocks: SharedFlow<Badge> = _badgeUnlocks

    suspend fun allSnapshot(): List<DrinkEntry> = dao.getAll().mapNotNull { it.toModel() }

    /** Counted drinks only (no Regular Coke). */
    suspend fun snapshot(): List<DrinkEntry> = allSnapshot().filter { it.brand.countsTowardStats }

    /** Validates and logs a drink. Returns the validation result; the entry is saved only when valid. */
    fun photoFile(filename: String) = photos.file(filename)

    suspend fun addDrink(drink: NewDrink, now: Instant = Instant.now()): Pair<EntryValidator.Result, DrinkEntry?> {
        val existing = allSnapshot()
        val streakBefore = currentStreak()
        val metric = settings.current().usesMetric
        val result = EntryValidator.validateNewEntry(drink.type, drink.customOunces, existing, metric, drink.timestamp, now)
        if (!result.isValid) return result to null

        val photoName = drink.photo?.let { photos.save(it) }
        val stateCode = drink.stateCode?.takeIf { isStateCanEligible(drink.specialEdition, drink.type) }
        val entry = DrinkEntry(
            type = drink.type,
            brand = drink.brand,
            timestamp = drink.timestamp,
            note = drink.note?.trim()?.takeIf { it.isNotEmpty() },
            specialEdition = drink.specialEdition,
            customOunces = drink.customOunces,
            rating = drink.rating,
            photoFilename = photoName,
            stateCode = stateCode,
            price = drink.price?.takeIf { it > 0 },
            placeName = drink.placeName?.trim()?.takeIf { it.isNotEmpty() },
            createdAt = now,
        )
        dao.insert(DrinkEntryEntity.from(entry))
        if (stateCode != null) collectStateCan(stateCode, photoName)
        afterChange()
        currentStreak().let { if (it != streakBefore) Telemetry.streakReached(it) }
        return result to entry
    }

    /** One-tap log of the person's usual drink (widget / quick add). Skips the form but not validation. */
    suspend fun quickAdd(type: DrinkType = DrinkType.REGULAR_CAN): EntryValidator.Result {
        val brand = settings.current().defaultBrand
        val last = snapshot().maxByOrNull { it.timestamp }
        val (result, entry) = addDrink(NewDrink(type = last?.type ?: type, brand = last?.brand ?: brand))
        // Widget logs aren't posted to the feed.
        if (entry != null) Telemetry.drinkLogged(entry, "Only Me", snapshot().size, source = "widget")
        return result
    }

    suspend fun update(entry: DrinkEntry) {
        dao.update(DrinkEntryEntity.from(entry))
        afterChange()
    }

    suspend fun delete(entry: DrinkEntry) {
        entry.photoFilename?.let { photos.delete(it) }
        dao.delete(entry.id)
        afterChange()
    }

    suspend fun deleteAll() {
        dao.deleteAll()
        photos.deleteAll()
        afterChange()
    }

    private suspend fun currentStreak() = Streaks.streakDays(snapshot(), settings.current().usedFreezeDates)

    // State cans

    suspend fun collectStateCan(code: String, photoFilename: String? = null) {
        settings.updateStateCan(code) { old ->
            StateCanRecord(
                collectedAtEpochMs = old?.collectedAtEpochMs ?: System.currentTimeMillis(),
                photos = (old?.photos.orEmpty() + listOfNotNull(photoFilename)).distinct(),
            )
        }
        checkBadges()
    }

    suspend fun uncollectStateCan(code: String) {
        settings.updateStateCan(code) { StateCanRecord(collectedAtEpochMs = null, photos = emptyList()) }
    }

    // Derived state

    suspend fun afterChange() {
        checkBadges()
        onEntriesChanged()
    }

    /** Unlocks anything newly earned. Badges are never taken away, matching iOS. */
    suspend fun checkBadges() {
        val all = snapshot()
        val s = settings.current()
        val streak = Streaks.streakDays(all, s.usedFreezeDates)
        val stateCount = settings.stateCans.first().values.count { it.isCollected }
        val earned = BadgeEngine.earnedBadgeIds(all, streak, stateCount) +
            if (allSnapshot().any { it.brand.isRegularCoke }) setOf(BadgeDefinitions.RELAPSE_ID) else emptySet()
        val newly = settings.unlockBadges(earned)
        newly.mapNotNull { BadgeDefinitions.byId[it] }.forEach { _badgeUnlocks.tryEmit(it) }
    }

    /** Friend badges come from Social, not from drinks: Plus One at 1, Fridge Pack at 3. */
    suspend fun checkFriendBadges(friendCount: Int) {
        val earned = buildSet {
            if (friendCount >= 1) add("plus_one")
            if (friendCount >= 3) add("fridge_pack")
        }
        if (earned.isEmpty()) return
        val newly = settings.unlockBadges(earned)
        newly.mapNotNull { BadgeDefinitions.byId[it] }.forEach { _badgeUnlocks.tryEmit(it) }
    }
}
