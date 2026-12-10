package co.brevinb.fridgecig.logic

import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.Volume
import java.time.Duration
import java.time.Instant

/** Abuse guards for new entries. Same limits as iOS `EntryValidator`. */
object EntryValidator {
    val minimumEntryInterval: Duration = Duration.ofMinutes(2)
    const val MAX_OUNCES_PER_ENTRY = 128.0
    const val MIN_OUNCES_PER_ENTRY = 1.0
    const val MAX_HOURS_IN_PAST = 24L
    const val MAX_MINUTES_IN_FUTURE = 5L
    val duplicateWindow: Duration = Duration.ofMinutes(2)

    data class Result(val isValid: Boolean, val message: String? = null, val title: String = "Can't Add Drink") {
        companion object {
            val VALID = Result(true)
            fun invalid(message: String, title: String = "Can't Add Drink") = Result(false, message, title)
        }
    }

    fun canAddEntry(lastEntryTime: Instant?, now: Instant = Instant.now()): Result {
        if (lastEntryTime != null) {
            val elapsed = Duration.between(lastEntryTime, now)
            // A negative gap means the newest entry is stamped in the future (edited time);
            // don't lock the person out until then.
            if (!elapsed.isNegative && elapsed < minimumEntryInterval) {
                return Result.invalid("Please wait a moment before adding another drink.", "Too Fast!")
            }
        }
        return Result.VALID
    }

    fun validateTimestamp(date: Instant, now: Instant = Instant.now()): Result {
        if (date.isAfter(now.plus(Duration.ofMinutes(MAX_MINUTES_IN_FUTURE)))) {
            return Result.invalid("Time cannot be more than $MAX_MINUTES_IN_FUTURE minutes in the future")
        }
        if (date.isBefore(now.minus(Duration.ofHours(MAX_HOURS_IN_PAST)))) {
            return Result.invalid("Time cannot be more than $MAX_HOURS_IN_PAST hours in the past")
        }
        return Result.VALID
    }

    fun validateOunces(ounces: Double, metric: Boolean): Result = when {
        ounces < MIN_OUNCES_PER_ENTRY -> Result.invalid("Minimum ${Volume.drink(MIN_OUNCES_PER_ENTRY, metric)} per entry")
        ounces > MAX_OUNCES_PER_ENTRY -> Result.invalid("Maximum ${Volume.drink(MAX_OUNCES_PER_ENTRY, metric)} per entry")
        else -> Result.VALID
    }

    fun isDuplicate(ounces: Double, type: DrinkType, existing: List<DrinkEntry>, now: Instant = Instant.now()): Result {
        val windowStart = now.minus(duplicateWindow)
        val dupe = existing.any {
            !it.timestamp.isBefore(windowStart) && !it.timestamp.isAfter(now) &&
                it.ounces == ounces && it.type == type
        }
        return if (dupe) {
            Result.invalid("Duplicate entry detected. Wait a few minutes before adding the same drink.", "Too Fast!")
        } else Result.VALID
    }

    /** Full check before adding a drink, in the same order as iOS. */
    fun validateNewEntry(
        type: DrinkType,
        customOunces: Double?,
        existing: List<DrinkEntry>,
        metric: Boolean,
        timestamp: Instant = Instant.now(),
        now: Instant = Instant.now(),
    ): Result {
        val lastEntryTime = existing.maxOfOrNull { it.timestamp }
        canAddEntry(lastEntryTime, now).takeIf { !it.isValid }?.let { return it }
        validateTimestamp(timestamp, now).takeIf { !it.isValid }?.let { return it }
        customOunces?.let { oz -> validateOunces(oz, metric).takeIf { !it.isValid }?.let { return it } }
        return isDuplicate(customOunces ?: type.ounces, type, existing, now)
    }
}
