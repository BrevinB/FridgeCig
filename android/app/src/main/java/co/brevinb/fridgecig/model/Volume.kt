package co.brevinb.fridgecig.model

import java.text.NumberFormat
import java.util.Locale
import kotlin.math.roundToLong

/** Which unit volumes are shown in. Everything is stored in US fluid ounces. */
enum class VolumeUnit(val raw: String, val title: String) {
    AUTOMATIC("automatic", "Automatic"),
    OUNCES("ounces", "Ounces (oz)"),
    METRIC("metric", "Metric (mL, L)");

    fun usesMetric(locale: Locale = Locale.getDefault()): Boolean = when (this) {
        // Only the US (and Liberia/Myanmar, which Android doesn't distinguish) use US customary.
        AUTOMATIC -> locale.country !in setOf("US", "LR", "MM")
        OUNCES -> false
        METRIC -> true
    }

    companion object {
        fun fromRaw(raw: String?) = entries.firstOrNull { it.raw == raw } ?: AUTOMATIC
    }
}

/** Formats ounce amounts in the person's chosen unit. Mirrors iOS `Volume`. */
object Volume {
    const val ML_PER_OUNCE = 29.5735

    private fun number(value: Double, maxFraction: Int): String =
        NumberFormat.getNumberInstance().apply {
            minimumFractionDigits = 0
            maximumFractionDigits = maxFraction
        }.format(value)

    /** One drink's size: "12 oz", "7.5 oz" or "355 mL". */
    fun drink(ounces: Double, metric: Boolean): String =
        if (metric) "${number((ounces * ML_PER_OUNCE).roundToLong().toDouble(), 0)} mL"
        else "${number(ounces, 1)} oz"

    /** A day-sized amount for tiles, never switching to liters. */
    fun dayParts(ounces: Double, metric: Boolean): Pair<String, String> =
        if (metric) number((ounces * ML_PER_OUNCE).roundToLong().toDouble(), 0) to "mL"
        else number(ounces.roundToLong().toDouble(), 0) to "oz"

    fun day(ounces: Double, metric: Boolean): String = dayParts(ounces, metric).let { "${it.first} ${it.second}" }

    fun dayUnitName(metric: Boolean) = if (metric) "Milliliters" else "Ounces"

    /** A running total: "1,086 oz", "850 mL" or "32.1 L". */
    fun totalParts(ounces: Double, metric: Boolean): Pair<String, String> {
        if (!metric) return number(ounces.roundToLong().toDouble(), 0) to "oz"
        val ml = ounces * ML_PER_OUNCE
        return if (ml < 1000) number(ml.roundToLong().toDouble(), 0) to "mL" else number(ml / 1000, 1) to "L"
    }

    fun total(ounces: Double, metric: Boolean): String = totalParts(ounces, metric).let { "${it.first} ${it.second}" }

    fun inputUnit(metric: Boolean) = if (metric) "mL" else "oz"

    fun inputText(fromOunces: Double, metric: Boolean): String =
        if (metric) String.format(Locale.US, "%.0f", (fromOunces * ML_PER_OUNCE).roundToLong().toDouble())
        else String.format(Locale.US, "%.1f", fromOunces)

    /** Typed text back to ounces, accepting "12.5" or a local "12,5". */
    fun ouncesFromInput(text: String, metric: Boolean): Double? {
        val value = text.trim().replace(',', '.').toDoubleOrNull() ?: return null
        return if (metric) value / ML_PER_OUNCE else value
    }
}
