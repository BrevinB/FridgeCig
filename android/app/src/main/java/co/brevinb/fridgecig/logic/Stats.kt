package co.brevinb.fridgecig.logic

import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.totalOunces
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters
import java.time.temporal.WeekFields
import java.util.Locale

/** Derived numbers for the Today card, Stats tab and widget. */
data class DrinkStats(
    val todayCount: Int,
    val todayOunces: Double,
    val weekCount: Int,
    val weekOunces: Double,
    val monthCount: Int,
    val monthOunces: Double,
    val allTimeCount: Int,
    val allTimeOunces: Double,
    val averagePerDay: Double,
    val mostPopularType: DrinkType?,
    val countByType: Map<DrinkType, Int>,
    /** Oldest first, today last. */
    val last7Days: List<Pair<LocalDate, Int>>,
    val hourHistogram: IntArray,
) {
    companion object {
        fun from(
            entries: List<DrinkEntry>,
            today: LocalDate = LocalDate.now(),
            zone: ZoneId = ZoneId.systemDefault(),
            locale: Locale = Locale.getDefault(),
        ): DrinkStats {
            val firstDayOfWeek: DayOfWeek = WeekFields.of(locale).firstDayOfWeek
            val weekStart = today.with(TemporalAdjusters.previousOrSame(firstDayOfWeek))
            val monthStart = today.withDayOfMonth(1)
            val byDay = entries.groupBy { it.day(zone) }
            val todays = byDay[today].orEmpty()
            val week = entries.filter { val d = it.day(zone); !d.isBefore(weekStart) && !d.isAfter(today) }
            val month = entries.filter { val d = it.day(zone); !d.isBefore(monthStart) && !d.isAfter(today) }
            val countByType = entries.groupingBy { it.type }.eachCount()
            val hours = IntArray(24).also { h -> entries.forEach { h[it.timestamp.atZone(zone).hour]++ } }
            return DrinkStats(
                todayCount = todays.size,
                todayOunces = todays.totalOunces(),
                weekCount = week.size,
                weekOunces = week.totalOunces(),
                monthCount = month.size,
                monthOunces = month.totalOunces(),
                allTimeCount = entries.size,
                allTimeOunces = entries.totalOunces(),
                averagePerDay = if (byDay.isEmpty()) 0.0 else entries.size.toDouble() / byDay.size,
                mostPopularType = countByType.maxByOrNull { it.value }?.key,
                countByType = countByType,
                last7Days = (6 downTo 0).map { off -> today.minusDays(off.toLong()).let { it to (byDay[it]?.size ?: 0) } },
                hourHistogram = hours,
            )
        }
    }
}
