package co.brevinb.fridgecig.model

enum class DrinkRating(val value: Int, val displayName: String, val description: String, val color: Long) {
    FLAT(1, "Flat", "Stale, lost its fizz", 0xFF8E8E93),
    MEH(2, "Meh", "Below average", 0xFFFF9500),
    DECENT(3, "Decent", "Solid, gets the job done", 0xFF007AFF),
    CRISP(4, "Crisp", "Great refreshment", 0xFF34C759),
    TRANSCENDENT(5, "Transcendent", "Perfect DC moment", 0xFFFFCC00);

    companion object {
        fun fromValue(value: Int?): DrinkRating? = entries.firstOrNull { it.value == value }
    }
}
