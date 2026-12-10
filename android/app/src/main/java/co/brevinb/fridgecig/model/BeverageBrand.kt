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
    COKE_ZERO_CAFFEINE_FREE("Coke Zero Caffeine Free", "CZCF", 0xFF8C592B, 0xFF59381F, true);

    companion object {
        fun fromRaw(raw: String?): BeverageBrand = entries.firstOrNull { it.raw == raw } ?: DIET_COKE
    }
}
