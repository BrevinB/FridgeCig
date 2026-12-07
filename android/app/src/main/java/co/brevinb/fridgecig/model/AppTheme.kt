package co.brevinb.fridgecig.model

/** App themes. Classic is free; the rest are Pro, as on iOS. */
enum class AppTheme(
    val raw: String,
    val displayName: String,
    val primary: Long,
    val secondary: Long,
    val accent: Long,
    val backgroundLight: Long,
    val backgroundDark: Long,
) {
    CLASSIC("classic", "Classic", 0xFFE3172B, 0xFFB80F1F, 0xFFE3172B, 0xFFF5F5F7, 0xFF141419),
    MIDNIGHT("midnight", "Midnight", 0xFF6666E6, 0xFF404099, 0xFF8080FF, 0xFFF0F0FA, 0xFF0D0D1F),
    NEON("neon", "Neon", 0xFFF24DB3, 0xFF9933CC, 0xFF00FFCC, 0xFFFAF2FA, 0xFF140A1A),
    FOREST("forest", "Forest", 0xFF33B366, 0xFF26804D, 0xFF66D980, 0xFFF2FAF5, 0xFF0A140F),
    SUNSET("sunset", "Sunset", 0xFFFF804D, 0xFFE64D66, 0xFFFFB34D, 0xFFFCF7F2, 0xFF1A0F0D);

    val isPremium: Boolean get() = this != CLASSIC

    companion object {
        fun fromRaw(raw: String?) = entries.firstOrNull { it.raw == raw } ?: CLASSIC
    }
}
