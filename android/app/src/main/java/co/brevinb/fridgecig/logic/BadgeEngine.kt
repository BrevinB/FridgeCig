package co.brevinb.fridgecig.logic

import co.brevinb.fridgecig.model.BadgeDefinitions
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.DrinkType.*
import co.brevinb.fridgecig.model.totalOunces
import java.time.DayOfWeek
import java.time.Duration
import java.time.ZoneId

/**
 * Works out which badges the history has earned. A straight port of the iOS
 * `BadgeStore.checkAchievements` rules, kept pure so it's unit-testable.
 */
object BadgeEngine {

    fun earnedBadgeIds(
        entries: List<DrinkEntry>,
        streak: Int,
        stateCansCollected: Int = 0,
        zone: ZoneId = ZoneId.systemDefault(),
    ): Set<String> {
        val earned = LinkedHashSet<String>()
        val count = entries.size

        BadgeDefinitions.milestoneThresholds.forEach { (id, t) -> if (count >= t) earned += id }
        BadgeDefinitions.streakThresholds.forEach { (id, t) -> if (streak >= t) earned += id }
        val ounces = entries.totalOunces()
        BadgeDefinitions.volumeThresholds.forEach { (id, t) -> if (ounces >= t) earned += id }
        val uniqueTypes = entries.mapTo(HashSet()) { it.type }.size
        BadgeDefinitions.varietyThresholds.forEach { (id, t) -> if (uniqueTypes >= t) earned += id }
        entries.mapNotNullTo(HashSet()) { it.specialEdition }.forEach { earned += it.badgeId }

        lifestyle(entries, streak, zone, earned)

        if (stateCansCollected >= 26) earned += "state_cans_half"
        if (stateCansCollected >= 52) earned += "state_cans_all"
        return earned
    }

    private fun lifestyle(entries: List<DrinkEntry>, streak: Int, zone: ZoneId, earned: MutableSet<String>) {
        val local = entries.map { it to it.timestamp.atZone(zone) }

        // Time of day
        for ((_, t) in local) {
            val hour = t.hour
            if (hour < 6) earned += "early_bird"
            if (hour in 0..3) earned += "night_owl"
            if (hour in 11..12) earned += "lunch_break"
            if (hour in 16..17) earned += "happy_hour"
            if (hour < 9) earned += "breakfast_of_champions"
            if (hour >= 21) earned += "dessert_drink"
            if (hour < 7) earned += "speedrunner"
        }

        // Day of week
        val weekdays = local.mapTo(HashSet()) { it.second.dayOfWeek }
        if (DayOfWeek.MONDAY in weekdays) earned += "monday_motivation"
        if (DayOfWeek.FRIDAY in weekdays) earned += "friday_feeling"
        if (DayOfWeek.SATURDAY in weekdays && DayOfWeek.SUNDAY in weekdays) earned += "weekend_warrior"

        // Per-day frequency
        val byDay = local.groupBy { it.second.toLocalDate() }
        for ((_, day) in byDay) {
            val n = day.size
            if (n >= 2) {
                val sorted = day.map { it.first.timestamp }.sorted()
                if (sorted.zipWithNext().any { (a, b) -> Duration.between(a, b) <= Duration.ofHours(1) }) {
                    earned += "double_fisting"
                }
            }
            if (n >= 3) earned += "triple_threat"
            if (n >= 5) earned += "dc_bender"
            if (n >= 7) earned += "absolute_unit"

            val hours = day.map { it.second.hour }
            if (hours.any { it < 8 } && hours.any { it >= 22 }) earned += "no_judgement"
            val morning = hours.any { it in 5..11 }
            val afternoon = hours.any { it in 12..17 }
            val night = hours.any { it >= 18 || it < 5 }
            if (morning && afternoon && night) earned += "all_nighter"
        }

        if (streak >= 14) earned += "main_character"

        val total = entries.size
        if (total >= 10) earned += "sharing_is_caring"
        if (total >= 50) earned += "its_not_an_addiction"
        if (total >= 200) earned += "send_help"
        if (total >= 500) earned += "professional"
        if (total >= 1000) earned += "dc_deity"

        fun countOf(vararg types: DrinkType) = entries.count { it.type in types }
        if (countOf(REGULAR_CAN, TALL_CAN, MINI_CAN) >= 20) earned += "can_collector"
        if (countOf(FOUNTAIN_SMALL, FOUNTAIN_MEDIUM, FOUNTAIN_LARGE, CAFE_FREESTYLE) >= 10) earned += "fountain_of_youth"
        if (countOf(
                FOUNTAIN_LARGE, MCDONALDS_LARGE, CHICKFILA_LARGE, SONIC_LARGE, SONIC_ROUTE_44,
                SEVEN_ELEVEN_BIG_GULP, SEVEN_ELEVEN_SUPER_BIG_GULP, SEVEN_ELEVEN_DOUBLE_GULP,
            ) >= 5) earned += "big_gulp_energy"
        if (countOf(GLASS_BOTTLE) >= 1) earned += "fancy_pants"
        if (countOf(BOTTLE_2_LITER) >= 1) earned += "two_liter_legend"
        if (countOf(MCDONALDS_SMALL, MCDONALDS_MEDIUM, MCDONALDS_LARGE) >= 5) earned += "mclovin_it"
        if (countOf(CHICKFILA_SMALL, CHICKFILA_MEDIUM, CHICKFILA_LARGE) >= 5) earned += "chick_fil_a_tier"

        val caffeineFree = entries.count { it.brand.isCaffeineFree }
        if (caffeineFree >= 1) earned += "plot_twist"
        if (caffeineFree >= 5) earned += "sleeping_well"

        // Holidays
        for ((_, t) in local) {
            val m = t.monthValue
            val d = t.dayOfMonth
            if (m == 1 && d == 1) earned += "new_year_new_dc"
            if (m == 10 && d == 31) earned += "spooky_sip"
            if (m == 11 && d in 22..28 && t.dayOfWeek == DayOfWeek.THURSDAY) earned += "turkey_and_dc"
            if (m == 12 && d == 25) earned += "holiday_spirit"
        }

        // Creature of habit: the same hour three consecutive days
        val days = byDay.keys.sorted()
        for (i in 0 until days.size - 2) {
            val (d1, d2, d3) = Triple(days[i], days[i + 1], days[i + 2])
            if (d1.plusDays(1) == d2 && d2.plusDays(1) == d3) {
                val h1 = byDay.getValue(d1).mapTo(HashSet()) { it.second.hour }
                val h2 = byDay.getValue(d2).mapTo(HashSet()) { it.second.hour }
                val h3 = byDay.getValue(d3).mapTo(HashSet()) { it.second.hour }
                if ((h1 intersect h2 intersect h3).isNotEmpty()) {
                    earned += "creature_of_habit"
                    break
                }
            }
        }
    }
}
