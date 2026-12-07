package co.brevinb.fridgecig.logic

import co.brevinb.fridgecig.model.DrinkEntry
import java.time.LocalDate
import java.time.ZoneId

/** Streak maths. A frozen day counts as logged. Dates are "yyyy-MM-dd" like iOS. */
object Streaks {
    fun dateKey(date: LocalDate): String = date.toString()

    fun streakDays(
        entries: List<DrinkEntry>,
        frozenDates: Set<String>,
        endingOn: LocalDate = LocalDate.now(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): Int {
        if (entries.isEmpty()) return 0
        val days = entries.mapTo(HashSet()) { it.day(zone) }
        var streak = 0
        var check = endingOn
        while (check in days || dateKey(check) in frozenDates) {
            streak++
            check = check.minusDays(1)
        }
        return streak
    }

    /** Streak through yesterday: what's at risk before today's log. */
    fun streakThroughYesterday(
        entries: List<DrinkEntry>,
        frozenDates: Set<String>,
        today: LocalDate = LocalDate.now(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): Int = streakDays(entries, frozenDates, today.minusDays(1), zone)

    fun streakIncludesFreeze(streak: Int, frozenDates: Set<String>, today: LocalDate = LocalDate.now()): Boolean =
        (0 until streak).any { dateKey(today.minusDays(it.toLong())) in frozenDates }

    /**
     * If yesterday had no drink but the streak was alive the day before, spend a
     * freeze on yesterday. Returns the date key to freeze, or null.
     */
    fun freezeToAutoUse(
        entries: List<DrinkEntry>,
        frozenDates: Set<String>,
        freezesAvailable: Int,
        today: LocalDate = LocalDate.now(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): String? {
        if (freezesAvailable <= 0) return null
        val yesterday = today.minusDays(1)
        val twoDaysAgo = today.minusDays(2)
        val days = entries.mapTo(HashSet()) { it.day(zone) }
        if (yesterday in days || dateKey(yesterday) in frozenDates) return null
        val aliveBefore = twoDaysAgo in days || dateKey(twoDaysAgo) in frozenDates
        return if (aliveBefore) dateKey(yesterday) else null
    }
}
