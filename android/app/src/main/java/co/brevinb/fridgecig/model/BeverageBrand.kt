package co.brevinb.fridgecig.model

/** Colours are ARGB so this file stays free of Android/Compose types. */
enum class BeverageBrand(
    val raw: String,
    val shortName: String,
    val color: Long,
    val secondaryColor: Long,
    val isCaffeineFree: Boolean,
) {
    DIET_COKE("Diet Coke", "DC", 0xFFE3172B, 0xFFE3172B, false),
    DIET_COKE_CAFFEINE_FREE("Diet Coke Caffeine Free", "DCCF", 0xFFD9A621, 0xFFF2D98C, true),
    COKE_ZERO("Coke Zero", "CZ", 0xFFE3172B, 0xFF141419, false),
    COKE_ZERO_CAFFEINE_FREE("Coke Zero Caffeine Free", "CZCF", 0xFF8C592B, 0xFF59381F, true),
    /**
     * The "shame" option: logged and shown, but never counted toward stats, streaks,
     * badges or the leaderboard. Hidden at the bottom of the brand picker.
     */
    REGULAR_COKE("Regular Coke", "RC", 0xFF736B66, 0xFF4D4745, false);

    val isRegularCoke: Boolean get() = this == REGULAR_COKE
    val countsTowardStats: Boolean get() = this != REGULAR_COKE

    /** Caffeine per 12 fl oz, from Coca-Cola: Diet Coke 46 mg, Coke Zero 34 mg. Matches iOS. */
    val caffeinePerTwelveOunces: Double
        get() = when (this) {
            DIET_COKE -> 46.0
            COKE_ZERO, REGULAR_COKE -> 34.0
            DIET_COKE_CAFFEINE_FREE, COKE_ZERO_CAFFEINE_FREE -> 0.0
        }

    fun caffeine(ounces: Double): Double = ounces * caffeinePerTwelveOunces / 12

    companion object {
        /** The brands we're loyal to: every picker and breakdown uses these. */
        val loyal: List<BeverageBrand> get() = entries.filter { it != REGULAR_COKE }

        fun fromRaw(raw: String?): BeverageBrand = entries.firstOrNull { it.raw == raw } ?: DIET_COKE
    }
}
