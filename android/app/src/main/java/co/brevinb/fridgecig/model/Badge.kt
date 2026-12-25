package co.brevinb.fridgecig.model

import java.time.Instant

data class Badge(
    val id: String,
    val type: BadgeType,
    val title: String,
    val description: String,
    /** iOS SF Symbol name; mapped to a Material icon in the UI. */
    val icon: String,
    val rarity: BadgeRarity,
    val unlockedAt: Instant? = null,
) {
    val isUnlocked: Boolean get() = unlockedAt != null

    /** Secret badges stay out of the locked list and the totals, and never post to the feed. */
    val isSecret: Boolean get() = id == BadgeDefinitions.RELAPSE_ID

    /** Fills `{drink}` / `{drinks}` with the brand's short name, and shows volume goals in the person's unit. */
    fun description(brand: BeverageBrand, metric: Boolean): String {
        var text = description
            .replace("{drinks}", "${brand.shortName}s")
            .replace("{drink}", brand.shortName)
        if (metric) {
            val match = Regex("""(\d+)\+ ounces""").find(text)
            if (match != null) {
                val ounces = match.groupValues[1].toDouble()
                text = text.replaceRange(match.range, "${Volume.total(ounces, metric = true)}+")
            }
        }
        return text
    }
}

enum class BadgeType { MILESTONE, STREAK, SPECIAL, VARIETY, VOLUME, LIFESTYLE }

enum class BadgeRarity(val color: Long) {
    COMMON(0xFF8E8E93),
    UNCOMMON(0xFF34C759),
    RARE(0xFF007AFF),
    EPIC(0xFFAF52DE),
    LEGENDARY(0xFFFF9500);

    val displayName: String get() = name.lowercase().replaceFirstChar { it.uppercase() }
}

object BadgeDefinitions {
    const val RELAPSE_ID = "the_relapse"

    private fun b(id: String, type: BadgeType, title: String, description: String, icon: String, rarity: BadgeRarity) =
        Badge(id, type, title, description, icon, rarity)

    val milestoneThresholds = linkedMapOf(
        "first_sip" to 1, "getting_started" to 10, "regular" to 25, "enthusiast" to 50,
        "dedicated" to 100, "centurion" to 250, "legend" to 500, "ultimate" to 1000,
    )

    val milestones = listOf(
        b("first_sip", BadgeType.MILESTONE, "First Sip", "Log your first {drink}", "flask.fill", BadgeRarity.COMMON),
        b("getting_started", BadgeType.MILESTONE, "Getting Started", "Log 10 {drinks}", "flame.fill", BadgeRarity.COMMON),
        b("regular", BadgeType.MILESTONE, "Regular", "Log 25 {drinks}", "star.fill", BadgeRarity.UNCOMMON),
        b("enthusiast", BadgeType.MILESTONE, "Enthusiast", "Log 50 {drinks}", "star.circle.fill", BadgeRarity.UNCOMMON),
        b("dedicated", BadgeType.MILESTONE, "Dedicated", "Log 100 {drinks}", "medal.fill", BadgeRarity.RARE),
        b("centurion", BadgeType.MILESTONE, "Centurion", "Log 250 {drinks}", "crown.fill", BadgeRarity.RARE),
        b("legend", BadgeType.MILESTONE, "Legend", "Log 500 {drinks}", "trophy.fill", BadgeRarity.EPIC),
        b("ultimate", BadgeType.MILESTONE, "Ultimate Fan", "Log 1000 {drinks}", "sparkles", BadgeRarity.LEGENDARY),
    )

    val streakThresholds = linkedMapOf(
        "streak_3" to 3, "streak_7" to 7, "streak_14" to 14, "streak_30" to 30, "streak_100" to 100,
    )

    val streaks = listOf(
        b("streak_3", BadgeType.STREAK, "Three-peat", "Maintain a 3-day streak", "3.circle.fill", BadgeRarity.COMMON),
        b("streak_7", BadgeType.STREAK, "Week Warrior", "Maintain a 7-day streak", "7.circle.fill", BadgeRarity.UNCOMMON),
        b("streak_14", BadgeType.STREAK, "Fortnight Fighter", "Maintain a 14-day streak", "calendar", BadgeRarity.RARE),
        b("streak_30", BadgeType.STREAK, "Monthly Master", "Maintain a 30-day streak", "calendar.badge.checkmark", BadgeRarity.EPIC),
        b("streak_100", BadgeType.STREAK, "Century Streak", "Maintain a 100-day streak", "bolt.shield.fill", BadgeRarity.LEGENDARY),
    )

    val volumeThresholds = linkedMapOf(
        "volume_100" to 128.0, "volume_500" to 500.0, "volume_1000" to 1000.0,
        "volume_5000" to 5000.0, "volume_10000" to 10000.0,
    )

    val volume = listOf(
        b("volume_100", BadgeType.VOLUME, "First Gallon", "Drink 128+ ounces total", "drop.circle.fill", BadgeRarity.COMMON),
        b("volume_500", BadgeType.VOLUME, "Half Grand", "Drink 500+ ounces total", "scalemass.fill", BadgeRarity.UNCOMMON),
        b("volume_1000", BadgeType.VOLUME, "Kiloounce Club", "Drink 1000+ ounces total", "waterbottle.fill", BadgeRarity.RARE),
        b("volume_5000", BadgeType.VOLUME, "Ocean Sipper", "Drink 5000+ ounces total", "water.waves", BadgeRarity.EPIC),
        b("volume_10000", BadgeType.VOLUME, "Hydration Hero", "Drink 10000+ ounces total", "hurricane", BadgeRarity.LEGENDARY),
    )

    val varietyThresholds = linkedMapOf(
        "variety_3" to 3, "variety_5" to 5, "variety_10" to 10, "variety_all" to DrinkType.entries.size,
    )

    val variety = listOf(
        b("variety_3", BadgeType.VARIETY, "Variety Seeker", "Try 3 different drink types", "square.grid.2x2.fill", BadgeRarity.COMMON),
        b("variety_5", BadgeType.VARIETY, "Explorer", "Try 5 different drink types", "map.fill", BadgeRarity.UNCOMMON),
        b("variety_10", BadgeType.VARIETY, "Adventurer", "Try 10 different drink types", "safari.fill", BadgeRarity.RARE),
        b("variety_all", BadgeType.VARIETY, "Completionist", "Try all drink types", "checkmark.seal.fill", BadgeRarity.EPIC),
    )

    val specialEditions: List<Badge> get() = SpecialEdition.entries.map { it.toBadge() }

    val lifestyle = listOf(
        // Time-based
        b("early_bird", BadgeType.LIFESTYLE, "Early Bird", "Log a {drink} before 6am. The real ones know.", "sunrise.fill", BadgeRarity.UNCOMMON),
        b("night_owl", BadgeType.LIFESTYLE, "Night Owl", "Log a {drink} after midnight. Sleep is overrated.", "moon.stars.fill", BadgeRarity.UNCOMMON),
        b("lunch_break", BadgeType.LIFESTYLE, "Lunch Break Essential", "Log a {drink} between 11am-1pm. The perfect midday pick-me-up.", "fork.knife", BadgeRarity.COMMON),
        b("happy_hour", BadgeType.LIFESTYLE, "Happy Hour", "Log a {drink} between 4-6pm. Who needs alcohol?", "party.popper.fill", BadgeRarity.COMMON),
        // Frequency-based (same day)
        b("double_fisting", BadgeType.LIFESTYLE, "Double Fisting", "Log 2 {drinks} within an hour. Hydration is key.", "hand.raised.fingers.spread.fill", BadgeRarity.UNCOMMON),
        b("triple_threat", BadgeType.LIFESTYLE, "Triple Threat", "Log 3 {drinks} in a single day. Caffeine? Never heard of too much.", "3.square.fill", BadgeRarity.RARE),
        b("dc_bender", BadgeType.LIFESTYLE, "Bender", "Log 5+ {drinks} in a single day. Are you okay? (We support you)", "figure.roll", BadgeRarity.EPIC),
        b("absolute_unit", BadgeType.LIFESTYLE, "Absolute Unit", "Log 7+ {drinks} in a single day. You're built different.", "bolt.trianglebadge.exclamationmark.fill", BadgeRarity.LEGENDARY),
        // Weekend/Day-based
        b("weekend_warrior", BadgeType.LIFESTYLE, "Weekend Warrior", "Log a {drink} on both Saturday and Sunday. No days off.", "calendar.badge.clock", BadgeRarity.COMMON),
        b("monday_motivation", BadgeType.LIFESTYLE, "Monday Motivation", "Log a {drink} on a Monday. The only way to survive.", "m.circle.fill", BadgeRarity.COMMON),
        b("friday_feeling", BadgeType.LIFESTYLE, "Friday Feeling", "Log a {drink} on a Friday. Weekend starts now.", "f.circle.fill", BadgeRarity.COMMON),
        // Funny milestones
        b("no_judgement", BadgeType.LIFESTYLE, "No Judgement Zone", "Log a {drink} before 8am AND after 10pm same day. We don't judge.", "eyes", BadgeRarity.RARE),
        b("creature_of_habit", BadgeType.LIFESTYLE, "Creature of Habit", "Log a {drink} at the same hour 3 days in a row. Routine is everything.", "repeat.circle.fill", BadgeRarity.RARE),
        b("speedrunner", BadgeType.LIFESTYLE, "Speedrunner", "Log a {drink} within 5 minutes of waking up (before 7am). Priorities.", "hare.fill", BadgeRarity.UNCOMMON),
        // Social/situational
        b("sharing_is_caring", BadgeType.LIFESTYLE, "Sharing is Caring", "Except {drinks}. Those are mine. (Log 10 {drinks})", "person.2.slash.fill", BadgeRarity.COMMON),
        b("main_character", BadgeType.LIFESTYLE, "Main Character Energy", "Log a {drink} every single day for 2 weeks. This is your story.", "sparkle.magnifyingglass", BadgeRarity.EPIC),
        b("its_not_an_addiction", BadgeType.LIFESTYLE, "It's Not an Addiction", "Log 50 {drinks} total. I can stop whenever I want.", "hand.raised.fill", BadgeRarity.UNCOMMON),
        b("send_help", BadgeType.LIFESTYLE, "Send Help", "Log 200 {drinks} total. Just kidding, send more {drink}.", "megaphone.fill", BadgeRarity.RARE),
        b("professional", BadgeType.LIFESTYLE, "Professional Drinker", "Log 500 {drinks} total. Put it on your resume.", "briefcase.fill", BadgeRarity.EPIC),
        b("dc_deity", BadgeType.LIFESTYLE, "Deity", "Log 1000 {drinks}. You have ascended.", "crown.fill", BadgeRarity.LEGENDARY),
        // Container-based
        b("can_collector", BadgeType.LIFESTYLE, "Can Collector", "Log 20 cans. Time to start a sculpture.", "shippingbox.fill", BadgeRarity.UNCOMMON),
        b("fountain_of_youth", BadgeType.LIFESTYLE, "Fountain of Youth", "Log 10 fountain drinks. Gas station gourmet.", "drop.circle.fill", BadgeRarity.UNCOMMON),
        b("plus_one", BadgeType.LIFESTYLE, "Plus One", "Add your first friend. Fridge cigs are better shared.", "person.2.fill", BadgeRarity.COMMON),
        b("fridge_pack", BadgeType.LIFESTYLE, "Fridge Pack", "Have 3 friends on FridgeCig. Every 12-pack starts somewhere.", "person.3.fill", BadgeRarity.RARE),
        b("big_gulp_energy", BadgeType.LIFESTYLE, "Big Gulp Energy", "Log 5 large fountain drinks. Go big or go home.", "arrow.up.circle.fill", BadgeRarity.RARE),
        b("fancy_pants", BadgeType.LIFESTYLE, "Fancy Pants", "Log a glass bottle {drink}. Pinky up.", "wineglass.fill", BadgeRarity.RARE),
        b("two_liter_legend", BadgeType.LIFESTYLE, "2 Liter Legend", "Log a 2 liter. Sharing? What's that?", "figure.stand", BadgeRarity.RARE),
        // Fast food specific
        b("mclovin_it", BadgeType.LIFESTYLE, "McLOVIN' It", "Log 5 McDonald's {drinks}. Ba da ba ba baa.", "m.circle.fill", BadgeRarity.UNCOMMON),
        b("chick_fil_a_tier", BadgeType.LIFESTYLE, "S-Tier Taste", "Log 5 Chick-fil-A {drinks}. Except on Sundays.", "c.circle.fill", BadgeRarity.UNCOMMON),
        // Funny combos
        b("breakfast_of_champions", BadgeType.LIFESTYLE, "Breakfast of Champions", "Log a {drink} before 9am. Coffee? Never met her.", "cup.and.saucer.fill", BadgeRarity.UNCOMMON),
        b("dessert_drink", BadgeType.LIFESTYLE, "Dessert Drink", "Log a {drink} after 9pm. The perfect nightcap.", "moon.fill", BadgeRarity.COMMON),
        b("all_nighter", BadgeType.LIFESTYLE, "All-Nighter", "Log {drinks} in 3 different time periods in one day. Morning, afternoon, and night.", "clock.badge.fill", BadgeRarity.RARE),
        // Seasonal/special
        b("new_year_new_dc", BadgeType.LIFESTYLE, "New Year, New Drink", "Log a {drink} on January 1st. Starting the year right.", "sparkles", BadgeRarity.RARE),
        b("spooky_sip", BadgeType.LIFESTYLE, "Spooky Sip", "Log a {drink} on Halloween. Trick or treat yourself.", "theatermasks.fill", BadgeRarity.RARE),
        b("turkey_and_dc", BadgeType.LIFESTYLE, "Turkey & Soda", "Log a {drink} on Thanksgiving. The real side dish.", "leaf.fill", BadgeRarity.RARE),
        b("holiday_spirit", BadgeType.LIFESTYLE, "Holiday Spirit(s)", "Log a {drink} on Christmas. 'Tis the season to be caffeinated.", "gift.fill", BadgeRarity.RARE),
        // Caffeine-free specific
        b("plot_twist", BadgeType.LIFESTYLE, "Plot Twist", "Log a caffeine-free {drink}. Chaotic neutral energy.", "arrow.triangle.swap", BadgeRarity.UNCOMMON),
        b("sleeping_well", BadgeType.LIFESTYLE, "Actually Sleeping Well", "Log 5 caffeine-free {drinks}. Look at you being responsible.", "bed.double.fill", BadgeRarity.RARE),
        // America 250 state can collection
        b("state_cans_half", BadgeType.LIFESTYLE, "Coast to Coast", "Collect 26 of the 52 America 250 state cans.", "map.fill", BadgeRarity.EPIC),
        b("state_cans_all", BadgeType.LIFESTYLE, "Sea to Shining Sea", "Collect all 52 America 250 state cans.", "flag.checkered", BadgeRarity.LEGENDARY),
        // Secret: only shows up once earned.
        b(RELAPSE_ID, BadgeType.LIFESTYLE, "The Relapse", "Logged a Regular Coke. We're not mad, just disappointed.", "eye.slash.fill", BadgeRarity.COMMON),
    )

    val all: List<Badge> by lazy { milestones + streaks + volume + variety + specialEditions + lifestyle }
    val byId: Map<String, Badge> by lazy { all.associateBy { it.id } }
}
