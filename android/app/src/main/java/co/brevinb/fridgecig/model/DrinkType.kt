package co.brevinb.fridgecig.model

/**
 * Container sizes. [raw] matches the iOS `DrinkType` raw values so data can move
 * between platforms unchanged.
 */
enum class DrinkType(val raw: String, val ounces: Double, val shortName: String) {
    REGULAR_CAN("Regular Can", 12.0, "Can"),
    TALL_CAN("Tall Can", 16.0, "Tall"),
    MINI_CAN("Mini Can", 7.5, "Mini"),
    BOTTLE_20OZ("20oz Bottle", 20.0, "20oz"),
    BOTTLE_2_LITER("2 Liter", 67.6, "2L"),
    MCDONALDS_SMALL("McDonald's Small", 16.0, "McD S"),
    MCDONALDS_MEDIUM("McDonald's Medium", 21.0, "McD M"),
    MCDONALDS_LARGE("McDonald's Large", 30.0, "McD L"),
    CHICKFILA_SMALL("Chick-fil-A Small", 16.0, "CFA S"),
    CHICKFILA_MEDIUM("Chick-fil-A Medium", 21.0, "CFA M"),
    CHICKFILA_LARGE("Chick-fil-A Large", 30.0, "CFA L"),
    FOUNTAIN_SMALL("Fountain Small", 16.0, "Ftn S"),
    FOUNTAIN_MEDIUM("Fountain Medium", 21.0, "Ftn M"),
    FOUNTAIN_LARGE("Fountain Large", 30.0, "Ftn L"),
    GLASS_BOTTLE("Glass Bottle", 12.0, "Glass Btl"),
    GLASS_WITH_ICE("Glass with Ice", 12.0, "Glass"),
    CAFE_FREESTYLE("Freestyle Machine", 20.0, "Freestyle"),
    // Chain cup sizes; can vary a little by store.
    SEVEN_ELEVEN_BIG_GULP("7-Eleven Big Gulp", 30.0, "Big Gulp"),
    SEVEN_ELEVEN_SUPER_BIG_GULP("7-Eleven Super Big Gulp", 44.0, "Super Gulp"),
    SEVEN_ELEVEN_DOUBLE_GULP("7-Eleven Double Gulp", 50.0, "Dbl Gulp"),
    SONIC_SMALL("Sonic Small", 14.0, "Sonic S"),
    SONIC_MEDIUM("Sonic Medium", 20.0, "Sonic M"),
    SONIC_LARGE("Sonic Large", 32.0, "Sonic L"),
    SONIC_ROUTE_44("Sonic Route 44", 44.0, "Rt 44");

    val displayName: String get() = raw

    val category: DrinkCategory
        get() = when (this) {
            REGULAR_CAN, TALL_CAN, MINI_CAN -> DrinkCategory.CANS
            BOTTLE_20OZ, BOTTLE_2_LITER, GLASS_BOTTLE -> DrinkCategory.BOTTLES
            MCDONALDS_SMALL, MCDONALDS_MEDIUM, MCDONALDS_LARGE -> DrinkCategory.MCDONALDS
            CHICKFILA_SMALL, CHICKFILA_MEDIUM, CHICKFILA_LARGE -> DrinkCategory.CHICKFILA
            FOUNTAIN_SMALL, FOUNTAIN_MEDIUM, FOUNTAIN_LARGE, CAFE_FREESTYLE, GLASS_WITH_ICE -> DrinkCategory.FOUNTAIN
            SEVEN_ELEVEN_BIG_GULP, SEVEN_ELEVEN_SUPER_BIG_GULP, SEVEN_ELEVEN_DOUBLE_GULP -> DrinkCategory.SEVEN_ELEVEN
            SONIC_SMALL, SONIC_MEDIUM, SONIC_LARGE, SONIC_ROUTE_44 -> DrinkCategory.SONIC
        }

    companion object {
        fun fromRaw(raw: String?): DrinkType? = entries.firstOrNull { it.raw == raw }
    }
}

enum class DrinkCategory(val raw: String) {
    CANS("Cans"),
    BOTTLES("Bottles"),
    MCDONALDS("McDonald's"),
    CHICKFILA("Chick-fil-A"),
    SEVEN_ELEVEN("7-Eleven"),
    SONIC("Sonic"),
    FOUNTAIN("Fountain");

    val types: List<DrinkType> get() = DrinkType.entries.filter { it.category == this }

    /** Drinks that come from somewhere worth naming (the guide's "Where from?"). Matches iOS. */
    val isRestaurant: Boolean get() = this in setOf(MCDONALDS, CHICKFILA, SONIC, SEVEN_ELEVEN, FOUNTAIN)

    /** Chain sizes only suggest that chain's locations. */
    val chainId: String?
        get() = when (this) {
            MCDONALDS -> "mcdonalds"
            CHICKFILA -> "chick-fil-a"
            SONIC -> "sonic"
            else -> null
        }
}
