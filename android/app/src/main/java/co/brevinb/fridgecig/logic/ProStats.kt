package co.brevinb.fridgecig.logic

import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.totalOunces
import java.text.NumberFormat
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters
import java.time.temporal.WeekFields
import java.util.Currency
import java.util.Locale

/** Prices, matching iOS PriceBook: a drink's own price, else its type's default. */
object Pricing {
    fun cost(entry: DrinkEntry, prices: Map<String, Double>): Double? = entry.price ?: prices[entry.type.raw]

    fun format(amount: Double, cents: Boolean = true, locale: Locale = Locale.getDefault()): String =
        NumberFormat.getCurrencyInstance(locale).apply {
            runCatching { currency = Currency.getInstance(locale) }
            maximumFractionDigits = if (cents) 2 else 0
            minimumFractionDigits = if (cents) 2 else 0
        }.format(amount)

    /** Typed text to an amount, accepting "2.50", "2,50" or "$2.50". */
    fun parse(text: String): Double? {
        val cleaned = text.filter { it.isDigit() || it == '.' || it == ',' }
        if (cleaned.isEmpty()) return null
        val normalized = if (cleaned.count { it == ',' } == 1 && '.' !in cleaned) cleaned.replace(',', '.') else cleaned.replace(",", "")
        return normalized.toDoubleOrNull()?.takeIf { it > 0 }
    }
}

enum class SpendingPeriod(val title: String) { WEEK("Week"), MONTH("Month"), YEAR("Year"), ALL("All Time") }

data class SpendingRow(val type: DrinkType, val total: Double, val count: Int)

data class SpendingSummary(val total: Double, val pricedCount: Int, val unpricedCount: Int, val byType: List<SpendingRow>) {
    val averagePerDrink: Double? get() = if (pricedCount > 0) total / pricedCount else null

    companion object {
        fun from(entries: List<DrinkEntry>, prices: Map<String, Double>): SpendingSummary {
            var total = 0.0
            var priced = 0
            var unpriced = 0
            val perType = mutableMapOf<DrinkType, Pair<Double, Int>>()
            for (e in entries) {
                val cost = Pricing.cost(e, prices)
                if (cost == null) { unpriced++; continue }
                total += cost
                priced++
                val (t, c) = perType[e.type] ?: (0.0 to 0)
                perType[e.type] = (t + cost) to (c + 1)
            }
            return SpendingSummary(total, priced, unpriced,
                perType.map { SpendingRow(it.key, it.value.first, it.value.second) }.sortedByDescending { it.total })
        }

        fun entries(
            all: List<DrinkEntry>,
            period: SpendingPeriod,
            today: LocalDate = LocalDate.now(),
            zone: ZoneId = ZoneId.systemDefault(),
            locale: Locale = Locale.getDefault(),
        ): List<DrinkEntry> {
            val start = when (period) {
                SpendingPeriod.WEEK -> today.with(TemporalAdjusters.previousOrSame(WeekFields.of(locale).firstDayOfWeek))
                SpendingPeriod.MONTH -> today.withDayOfMonth(1)
                SpendingPeriod.YEAR -> today.withDayOfYear(1)
                SpendingPeriod.ALL -> return all
            }
            return all.filter { val d = it.day(zone); !d.isBefore(start) && !d.isAfter(today) }
        }
    }
}

/** Patterns across every logged drink, matching iOS DrinkInsights. */
class DrinkInsights(entries: List<DrinkEntry>, today: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()) {
    val dayCounts: Map<LocalDate, Int> = entries.groupingBy { it.day(zone) }.eachCount()
    val hourly: IntArray = IntArray(24).also { h -> entries.forEach { h[it.timestamp.atZone(zone).hour]++ } }
    /** Monday first (ISO), index 0..6. */
    val weekday: IntArray = IntArray(7).also { w -> entries.forEach { w[it.day(zone).dayOfWeek.value - 1]++ } }
    /** Last 12 months, oldest first. */
    val months: List<Pair<YearMonth, Int>> = YearMonth.from(today).let { now ->
        val byMonth = entries.groupingBy { YearMonth.from(it.day(zone)) }.eachCount()
        (11 downTo 0).map { back -> now.minusMonths(back.toLong()).let { it to (byMonth[it] ?: 0) } }
    }
    private val monthEntries = entries.filter { YearMonth.from(it.day(zone)) == YearMonth.from(today) }
    val caffeineThisMonthMg: Double = monthEntries.sumOf { it.brand.caffeine(it.ounces) }
    val daysLoggedThisMonth: Int = monthEntries.map { it.day(zone) }.toSet().size

    val peakHour: Int? get() = hourly.withIndex().maxByOrNull { it.value }?.takeIf { it.value > 0 }?.index
    val peakWeekday: DayOfWeek? get() = weekday.withIndex().maxByOrNull { it.value }?.takeIf { it.value > 0 }?.let { DayOfWeek.of(it.index + 1) }
    val caffeinePerLoggedDayMg: Double? get() = if (daysLoggedThisMonth > 0) caffeineThisMonthMg / daysLoggedThisMonth else null
}

/** One month, wrapped: the numbers on a monthly recap card. */
data class MonthRecap(
    val month: YearMonth,
    val drinks: Int,
    val ounces: Double,
    val daysLogged: Int,
    val daysInPeriod: Int,
    val longestStreak: Int,
    val topType: DrinkType?,
    val topBrand: BeverageBrand?,
    val biggestDay: Pair<LocalDate, Int>?,
    val caffeineMg: Double,
    val specialEditions: Int,
    val peakHour: Int?,
) {
    companion object {
        /** Months with at least one drink, newest first. */
        fun months(entries: List<DrinkEntry>, zone: ZoneId = ZoneId.systemDefault()): List<YearMonth> =
            entries.map { YearMonth.from(it.day(zone)) }.distinct().sortedDescending()

        fun make(month: YearMonth, entries: List<DrinkEntry>, today: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()): MonthRecap? {
            val inMonth = entries.filter { YearMonth.from(it.day(zone)) == month }
            if (inMonth.isEmpty()) return null
            val days = inMonth.map { it.day(zone) }.toSortedSet()
            var longest = 0
            var run = 0
            var prev: LocalDate? = null
            for (d in days) {
                run = if (prev != null && prev.plusDays(1) == d) run + 1 else 1
                longest = maxOf(longest, run)
                prev = d
            }
            val byDay = inMonth.groupingBy { it.day(zone) }.eachCount()
            val daysInPeriod = if (month == YearMonth.from(today)) today.dayOfMonth else month.lengthOfMonth()
            return MonthRecap(
                month = month,
                drinks = inMonth.size,
                ounces = inMonth.totalOunces(),
                daysLogged = days.size,
                daysInPeriod = daysInPeriod,
                longestStreak = longest,
                topType = inMonth.groupingBy { it.type }.eachCount().maxByOrNull { it.value }?.key,
                topBrand = inMonth.groupingBy { it.brand }.eachCount().maxByOrNull { it.value }?.key,
                biggestDay = byDay.maxByOrNull { it.value }?.toPair(),
                caffeineMg = inMonth.sumOf { it.brand.caffeine(it.ounces) },
                specialEditions = inMonth.mapNotNull { it.specialEdition }.distinct().size,
                peakHour = DrinkInsights(inMonth, today, zone).peakHour,
            )
        }
    }
}

/** This week's numbers for the weekly recap card. */
object WeekRecaps {
    fun current(
        entries: List<DrinkEntry>,
        today: LocalDate = LocalDate.now(),
        zone: ZoneId = ZoneId.systemDefault(),
        locale: Locale = Locale.getDefault(),
    ): co.brevinb.fridgecig.ui.share.WeekRecap {
        val start = today.with(TemporalAdjusters.previousOrSame(WeekFields.of(locale).firstDayOfWeek))
        val week = entries.filter { val d = it.day(zone); !d.isBefore(start) && !d.isAfter(start.plusDays(6)) }
        val last = entries.filter { val d = it.day(zone); !d.isBefore(start.minusDays(7)) && d.isBefore(start) }
        val byDay = week.groupingBy { it.day(zone) }.eachCount()
        return co.brevinb.fridgecig.ui.share.WeekRecap(
            start = start,
            drinks = week.size,
            ounces = week.totalOunces(),
            daysLogged = byDay.size,
            topType = week.groupingBy { it.type }.eachCount().maxByOrNull { it.value }?.key?.displayName,
            bestDay = byDay.maxByOrNull { it.value }?.key?.dayOfWeek?.getDisplayName(java.time.format.TextStyle.FULL, locale),
            change = if (last.isEmpty()) null else week.size - last.size,
        )
    }
}
