package co.brevinb.fridgecig.model

enum class SpecialEditionCategory(val raw: String) {
    LIMITED("Limited Editions"),
    DIET_COKE_FLAVORS("DC Flavors"),
    COKE_CREATIONS("Coca-Cola Creations"),
}

/**
 * Limited releases and flavours. Hardcoded for now, matching iOS (see the special
 * editions roadmap). [icon] is the iOS SF Symbol name; the UI maps it to a
 * Material icon.
 */
enum class SpecialEdition(
    val raw: String,
    val category: SpecialEditionCategory,
    val icon: String,
    val rarity: BadgeRarity,
    val badgeDescription: String,
) {
    // Limited Editions
    FIFA_2026("FIFA World Cup 2026", SpecialEditionCategory.LIMITED, "soccerball", BadgeRarity.LEGENDARY,
        "Enjoyed a FIFA World Cup 2026 limited edition"),
    SUMMER_VIBES("Summer Vibes 2025", SpecialEditionCategory.LIMITED, "sun.max.fill", BadgeRarity.EPIC,
        "Tried the Summer Vibes limited release"),
    HOLIDAY_SEASON("Holiday Season", SpecialEditionCategory.LIMITED, "gift.fill", BadgeRarity.EPIC,
        "Celebrated with a Holiday Season edition"),
    RETRO_EDITION("Retro Edition", SpecialEditionCategory.LIMITED, "clock.arrow.circlepath", BadgeRarity.RARE,
        "Sipped on a classic Retro Edition"),
    AMERICA_250("America 250", SpecialEditionCategory.LIMITED, "flag.fill", BadgeRarity.LEGENDARY,
        "Celebrated America's 250th birthday with a patriotic edition"),
    DEVIL_WEARS_PRADA_2("Devil Wears Prada 2", SpecialEditionCategory.LIMITED, "handbag.fill", BadgeRarity.LEGENDARY,
        "Sipped the Devil Wears Prada 2 promo edition. That's all."),
    HOLIDAY_CREAMY_VANILLA("Holiday Creamy Vanilla", SpecialEditionCategory.LIMITED, "snowflake", BadgeRarity.EPIC,
        "Got cozy with a Holiday Creamy Vanilla"),

    // DC Flavors
    ZERO_SUGAR_LIME("Zero Sugar Lime", SpecialEditionCategory.DIET_COKE_FLAVORS, "leaf.fill", BadgeRarity.UNCOMMON,
        "Tasted the Zero Sugar Lime variant"),
    CHERRY_VANILLA("Cherry Vanilla", SpecialEditionCategory.DIET_COKE_FLAVORS, "heart.fill", BadgeRarity.UNCOMMON,
        "Enjoyed the Cherry Vanilla flavor"),
    GINGER_LIME("Ginger Lime", SpecialEditionCategory.DIET_COKE_FLAVORS, "leaf.circle.fill", BadgeRarity.UNCOMMON,
        "Sipped the botanical Ginger Lime"),
    FEISTY_CHERRY("Feisty Cherry", SpecialEditionCategory.DIET_COKE_FLAVORS, "flame.fill", BadgeRarity.UNCOMMON,
        "Tried the bold Feisty Cherry"),
    TWISTED_MANGO("Twisted Mango", SpecialEditionCategory.DIET_COKE_FLAVORS, "tropicalstorm", BadgeRarity.UNCOMMON,
        "Enjoyed the tropical Twisted Mango"),
    ZESTY_BLOOD_ORANGE("Zesty Blood Orange", SpecialEditionCategory.DIET_COKE_FLAVORS, "circle.hexagongrid.fill", BadgeRarity.UNCOMMON,
        "Tasted the tangy Zesty Blood Orange"),
    STRAWBERRY_GUAVA("Strawberry Guava", SpecialEditionCategory.DIET_COKE_FLAVORS, "heart.circle.fill", BadgeRarity.UNCOMMON,
        "Tried the fruity Strawberry Guava"),
    BLUEBERRY_ACAI("Blueberry Acai", SpecialEditionCategory.DIET_COKE_FLAVORS, "circle.grid.cross.fill", BadgeRarity.UNCOMMON,
        "Enjoyed the exotic Blueberry Acai"),
    DIET_CHERRY("Diet Cherry", SpecialEditionCategory.DIET_COKE_FLAVORS, "apple.meditate", BadgeRarity.UNCOMMON,
        "Classic Diet Cherry - back permanently"),
    CHERRY_FLOAT("Cherry Float", SpecialEditionCategory.DIET_COKE_FLAVORS, "mug.fill", BadgeRarity.RARE,
        "Enjoyed the creamy Cherry Float"),
    RETRO_LIME("Retro Lime", SpecialEditionCategory.DIET_COKE_FLAVORS, "clock.badge.checkmark.fill", BadgeRarity.RARE,
        "Sipped the returning classic, Diet Coke Lime"),
    ORANGE_CREAM("Orange Cream", SpecialEditionCategory.DIET_COKE_FLAVORS, "sun.horizon.fill", BadgeRarity.RARE,
        "Went nostalgic with an Orange Cream"),

    // Coca-Cola Creations
    STARLIGHT("Starlight", SpecialEditionCategory.COKE_CREATIONS, "star.fill", BadgeRarity.LEGENDARY,
        "Experienced the cosmic Starlight edition"),
    DREAMWORLD("Dreamworld", SpecialEditionCategory.COKE_CREATIONS, "moon.stars.fill", BadgeRarity.LEGENDARY,
        "Explored the Dreamworld limited flavor"),
    MARSHMELLO("Marshmello", SpecialEditionCategory.COKE_CREATIONS, "music.note", BadgeRarity.LEGENDARY,
        "Vibed with the Marshmello collaboration"),
    BYTE("Byte", SpecialEditionCategory.COKE_CREATIONS, "gamecontroller.fill", BadgeRarity.EPIC,
        "Tasted pixels with the gaming-inspired Byte"),
    MOVE("Move", SpecialEditionCategory.COKE_CREATIONS, "figure.dance", BadgeRarity.EPIC,
        "Danced with the Rosalía collab Move"),
    ULTIMATE("Ultimate", SpecialEditionCategory.COKE_CREATIONS, "bolt.shield.fill", BadgeRarity.LEGENDARY,
        "Leveled up with the League of Legends Ultimate"),
    Y3000("Y3000", SpecialEditionCategory.COKE_CREATIONS, "cpu.fill", BadgeRarity.LEGENDARY,
        "Tried the AI co-created Y3000 from the future"),
    K_WAVE("K-Wave", SpecialEditionCategory.COKE_CREATIONS, "waveform.circle.fill", BadgeRarity.EPIC,
        "Felt the K-Pop magic with K-Wave"),
    HAPPY_TEARS("Happy Tears", SpecialEditionCategory.COKE_CREATIONS, "face.smiling.fill", BadgeRarity.EPIC,
        "Tasted happy tears with peach and minerals"),
    OREO("Oreo", SpecialEditionCategory.COKE_CREATIONS, "circle.circle.fill", BadgeRarity.EPIC,
        "Enjoyed the cookie-inspired Oreo collab");

    /**
     * Name shown in the UI. [raw] is what's saved, synced and used for the badge id,
     * so fix a name here rather than changing the raw value.
     */
    val displayName: String get() = when (this) {
        RETRO_LIME -> "Diet Coke Lime"
        else -> raw
    }

    /** Same id scheme as iOS: `special_` + lowercased raw value with spaces as underscores. */
    val badgeId: String get() = "special_" + raw.lowercase().replace(" ", "_")

    fun toBadge(): Badge = Badge(
        id = badgeId,
        type = BadgeType.SPECIAL,
        title = displayName,
        description = badgeDescription,
        icon = icon,
        rarity = rarity,
    )

    companion object {
        /** Lenient: an edition added in a newer build decodes to null instead of failing. */
        fun fromRaw(raw: String?): SpecialEdition? = entries.firstOrNull { it.raw == raw }
        fun editions(category: SpecialEditionCategory) = entries.filter { it.category == category }
    }
}
