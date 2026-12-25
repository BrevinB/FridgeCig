package co.brevinb.fridgecig.ui

import androidx.annotation.DrawableRes
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.ui.graphics.vector.ImageVector
import co.brevinb.fridgecig.R
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkCategory
import co.brevinb.fridgecig.model.DrinkType

/** Either one of the app's own drawn icons or a Material icon. */
sealed interface FcIcon {
    data class Drawable(@DrawableRes val res: Int) : FcIcon
    data class Vector(val vector: ImageVector) : FcIcon
}

val DrinkType.icon: FcIcon
    get() = when (this) {
        DrinkType.REGULAR_CAN, DrinkType.TALL_CAN -> FcIcon.Drawable(R.drawable.ic_can)
        DrinkType.MINI_CAN -> FcIcon.Drawable(R.drawable.ic_mini_can)
        DrinkType.BOTTLE_20OZ, DrinkType.GLASS_BOTTLE -> FcIcon.Drawable(R.drawable.ic_bottle)
        DrinkType.BOTTLE_2_LITER -> FcIcon.Drawable(R.drawable.ic_two_liter)
        DrinkType.GLASS_WITH_ICE -> FcIcon.Drawable(R.drawable.ic_glass_ice)
        DrinkType.FOUNTAIN_SMALL, DrinkType.FOUNTAIN_MEDIUM, DrinkType.FOUNTAIN_LARGE -> FcIcon.Drawable(R.drawable.ic_fountain_cup)
        DrinkType.MCDONALDS_SMALL, DrinkType.MCDONALDS_MEDIUM, DrinkType.MCDONALDS_LARGE -> FcIcon.Vector(Icons.Filled.Fastfood)
        DrinkType.CHICKFILA_SMALL, DrinkType.CHICKFILA_MEDIUM, DrinkType.CHICKFILA_LARGE -> FcIcon.Vector(Icons.Filled.LunchDining)
        DrinkType.CAFE_FREESTYLE -> FcIcon.Vector(Icons.Filled.WaterDrop)
        DrinkType.SEVEN_ELEVEN_BIG_GULP, DrinkType.SEVEN_ELEVEN_SUPER_BIG_GULP, DrinkType.SEVEN_ELEVEN_DOUBLE_GULP -> FcIcon.Vector(Icons.Filled.LocalConvenienceStore)
        DrinkType.SONIC_SMALL, DrinkType.SONIC_MEDIUM, DrinkType.SONIC_LARGE, DrinkType.SONIC_ROUTE_44 -> FcIcon.Vector(Icons.Filled.DirectionsCar)
    }

val DrinkCategory.icon: FcIcon
    get() = when (this) {
        DrinkCategory.CANS -> FcIcon.Drawable(R.drawable.ic_can)
        DrinkCategory.BOTTLES -> FcIcon.Drawable(R.drawable.ic_bottle)
        DrinkCategory.MCDONALDS -> FcIcon.Vector(Icons.Filled.Fastfood)
        DrinkCategory.CHICKFILA -> FcIcon.Vector(Icons.Filled.LunchDining)
        DrinkCategory.SEVEN_ELEVEN -> FcIcon.Vector(Icons.Filled.LocalConvenienceStore)
        DrinkCategory.SONIC -> FcIcon.Vector(Icons.Filled.DirectionsCar)
        DrinkCategory.FOUNTAIN -> FcIcon.Drawable(R.drawable.ic_fountain_cup)
    }

val BeverageBrand.iconRes: Int
    get() = when (this) {
        BeverageBrand.DIET_COKE -> R.drawable.ic_diet_coke
        BeverageBrand.DIET_COKE_CAFFEINE_FREE -> R.drawable.ic_diet_coke_caffeine_free
        BeverageBrand.COKE_ZERO -> R.drawable.ic_coke_zero
        BeverageBrand.COKE_ZERO_CAFFEINE_FREE -> R.drawable.ic_coke_zero_caffeine_free
        BeverageBrand.REGULAR_COKE -> R.drawable.ic_regular_coke
    }

/** iOS SF Symbol names (used by badges and editions) to the nearest Material icon. */
fun symbolIcon(name: String): ImageVector = when (name) {
    "flask.fill" -> Icons.Filled.Science
    "flame.fill" -> Icons.Filled.LocalFireDepartment
    "star.fill", "star.circle.fill" -> Icons.Filled.Star
    "medal.fill" -> Icons.Filled.MilitaryTech
    "crown.fill" -> Icons.Filled.WorkspacePremium
    "trophy.fill" -> Icons.Filled.EmojiEvents
    "sparkles", "sparkle.magnifyingglass" -> Icons.Filled.AutoAwesome
    "3.circle.fill" -> Icons.Filled.Filter3
    "7.circle.fill" -> Icons.Filled.Filter7
    "3.square.fill" -> Icons.Filled.Looks3
    "calendar", "calendar.badge.checkmark", "calendar.badge.clock" -> Icons.Filled.CalendarMonth
    "bolt.shield.fill" -> Icons.Filled.Shield
    "drop.circle.fill", "drop.fill" -> Icons.Filled.WaterDrop
    "scalemass.fill" -> Icons.Filled.Scale
    "waterbottle.fill" -> Icons.Filled.LocalDrink
    "water.waves" -> Icons.Filled.Waves
    "hurricane", "tropicalstorm" -> Icons.Filled.Cyclone
    "square.grid.2x2.fill", "circle.grid.cross.fill", "circle.hexagongrid.fill" -> Icons.Filled.GridView
    "map.fill" -> Icons.Filled.Map
    "safari.fill" -> Icons.Filled.Explore
    "checkmark.seal.fill" -> Icons.Filled.Verified
    "sunrise.fill", "sun.horizon.fill" -> Icons.Filled.WbTwilight
    "moon.stars.fill", "moon.fill" -> Icons.Filled.NightsStay
    "fork.knife" -> Icons.Filled.Restaurant
    "party.popper.fill" -> Icons.Filled.Celebration
    "hand.raised.fingers.spread.fill", "hand.raised.fill" -> Icons.Filled.FrontHand
    "figure.roll", "figure.stand", "figure.dance" -> Icons.Filled.Accessibility
    "bolt.trianglebadge.exclamationmark.fill" -> Icons.Filled.Bolt
    "m.circle.fill" -> Icons.Filled.Fastfood
    "f.circle.fill" -> Icons.Filled.Weekend
    "c.circle.fill" -> Icons.Filled.LunchDining
    "eyes" -> Icons.Filled.Visibility
    "repeat.circle.fill" -> Icons.Filled.Repeat
    "hare.fill" -> Icons.Filled.Speed
    "person.2.slash.fill" -> Icons.Filled.PersonOff
    "person.2.fill" -> Icons.Filled.People
    "person.3.fill" -> Icons.Filled.Groups
    "megaphone.fill" -> Icons.Filled.Campaign
    "briefcase.fill" -> Icons.Filled.Work
    "shippingbox.fill" -> Icons.Filled.Inventory2
    "arrow.up.circle.fill" -> Icons.Filled.ArrowCircleUp
    "wineglass.fill" -> Icons.Filled.WineBar
    "cup.and.saucer.fill", "mug.fill" -> Icons.Filled.Coffee
    "clock.badge.fill", "clock.arrow.circlepath", "clock.badge.checkmark.fill" -> Icons.Filled.Schedule
    "theatermasks.fill" -> Icons.Filled.TheaterComedy
    "leaf.fill", "leaf.circle.fill" -> Icons.Filled.Eco
    "gift.fill" -> Icons.Filled.CardGiftcard
    "arrow.triangle.swap" -> Icons.Filled.SwapHoriz
    "bed.double.fill" -> Icons.Filled.Bed
    "flag.checkered" -> Icons.Filled.SportsScore
    "flag.fill" -> Icons.Filled.Flag
    "soccerball" -> Icons.Filled.SportsSoccer
    "sun.max.fill" -> Icons.Filled.WbSunny
    "handbag.fill" -> Icons.Filled.ShoppingBag
    "snowflake" -> Icons.Filled.AcUnit
    "heart.fill", "heart.circle.fill" -> Icons.Filled.Favorite
    "apple.meditate" -> Icons.Filled.SelfImprovement
    "music.note" -> Icons.Filled.MusicNote
    "gamecontroller.fill" -> Icons.Filled.SportsEsports
    "cpu.fill" -> Icons.Filled.Memory
    "waveform.circle.fill" -> Icons.Filled.GraphicEq
    "face.smiling.fill" -> Icons.Filled.SentimentVerySatisfied
    "circle.circle.fill" -> Icons.Filled.Cookie
    else -> Icons.Outlined.EmojiEvents
}
