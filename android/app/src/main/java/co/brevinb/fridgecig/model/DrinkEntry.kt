package co.brevinb.fridgecig.model

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

data class DrinkEntry(
    val id: String = UUID.randomUUID().toString().uppercase(),
    val type: DrinkType,
    val brand: BeverageBrand = BeverageBrand.DIET_COKE,
    val timestamp: Instant = Instant.now(),
    val note: String? = null,
    val specialEdition: SpecialEdition? = null,
    val customOunces: Double? = null,
    val rating: DrinkRating? = null,
    val photoFilename: String? = null,
    /** Two-letter state code, only meaningful for America 250 mini cans. */
    val stateCode: String? = null,
    /** What this one drink cost, if different from its type's default price (Pro). */
    val price: Double? = null,
    /** Where it came from (Restaurant Guide place name), for fountain drinks. */
    val placeName: String? = null,
    /** When the entry was actually created, for the audit trail. Never edited. */
    val createdAt: Instant = Instant.now(),
) {
    val ounces: Double get() = customOunces ?: type.ounces
    val hasPhoto: Boolean get() = photoFilename != null

    fun day(zone: ZoneId = ZoneId.systemDefault()): LocalDate = timestamp.atZone(zone).toLocalDate()
}

fun List<DrinkEntry>.totalOunces(): Double = sumOf { it.ounces }

/** America 250 state cans only come as mini cans. */
fun isStateCanEligible(edition: SpecialEdition?, type: DrinkType?): Boolean =
    edition == SpecialEdition.AMERICA_250 && type == DrinkType.MINI_CAN
