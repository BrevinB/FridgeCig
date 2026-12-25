package co.brevinb.fridgecig.guide

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/** What a place pours when you order a Diet Coke. Raw values match the server enum. */
@Serializable
enum class DietPour(val title: String, val shortTitle: String, val subtitle: String) {
    @SerialName("dietCoke") DIET_COKE("Real Diet Coke", "Diet Coke", "The real thing."),
    @SerialName("dietPepsi") DIET_PEPSI("Diet Pepsi", "Diet Pepsi", "Pepsi fountain, or Pepsi Zero."),
    @SerialName("otherDiet") OTHER_DIET("Another diet cola", "another diet cola", "Store brand, RC, or something they wouldn't name."),
    @SerialName("noDiet") NO_DIET("No diet cola", "no diet cola", "Nothing diet on the menu.");

    val raw: String get() = when (this) {
        DIET_COKE -> "dietCoke"
        DIET_PEPSI -> "dietPepsi"
        OTHER_DIET -> "otherDiet"
        NO_DIET -> "noDiet"
    }
}

@Serializable
data class GuideChain(
    val id: String,
    val name: String,
    val aliases: List<String> = emptyList(),
    @SerialName("default_pour") val defaultPour: DietPour,
    val confidence: String? = null,
    @SerialName("source_url") val sourceUrl: String? = null,
    @SerialName("checked_on") val checkedOn: String? = null,
    val note: String? = null,
    @SerialName("switch_pour") val switchPour: DietPour? = null,
    @SerialName("switch_starts") val switchStarts: String? = null,
    @SerialName("switch_ends") val switchEnds: String? = null,
) {
    sealed interface Status {
        data class Pour(val pour: DietPour) : Status
        data class Switching(val from: DietPour, val to: DietPour) : Status
    }

    val switchStartDate: LocalDate? get() = switchStarts?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
    val isLowConfidence: Boolean get() = confidence == "low"

    fun status(today: LocalDate = LocalDate.now()): Status {
        val to = switchPour ?: return Status.Pour(defaultPour)
        val start = switchStartDate ?: return Status.Pour(defaultPour)
        if (today.isBefore(start)) return Status.Pour(defaultPour)
        val end = switchEnds?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
        if (end != null && today.isAfter(end)) return Status.Pour(to)
        return Status.Switching(defaultPour, to)
    }

    /**
     * The place name's first one or more whole words must equal the chain name or an
     * alias, so "AMC Dine-In" matches AMC but "Amchi Grill" doesn't. Mirrors the server.
     */
    fun matches(placeName: String): Boolean {
        val targets = (listOf(name) + aliases).map(::squash).filter { it.isNotEmpty() }.toSet()
        var prefix = ""
        for (word in placeName.lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }.take(6)) {
            prefix += squash(word)
            if (prefix in targets) return true
        }
        return false
    }

    companion object {
        /** Lower-case ASCII letters and digits only ("McDonald’s" → "mcdonalds"). Same rule as the server. */
        fun squash(s: String): String = s.lowercase().filter { it in 'a'..'z' || it in '0'..'9' }
    }
}

/** A reported place with per-pour counts: a row of `nearby_places`. */
@Serializable
data class GuidePlace(
    val id: String,
    val name: String,
    val address: String? = null,
    val latitude: Double,
    val longitude: Double,
    @SerialName("chain_id") val chainId: String? = null,
    @SerialName("chain_name") val chainName: String? = null,
    @SerialName("chain_default") val chainDefault: DietPour? = null,
    @SerialName("diet_coke_count") val dietCokeCount: Int = 0,
    @SerialName("diet_pepsi_count") val dietPepsiCount: Int = 0,
    @SerialName("other_diet_count") val otherDietCount: Int = 0,
    @SerialName("no_diet_count") val noDietCount: Int = 0,
    @SerialName("imposter_count") val imposterCount: Int = 0,
    @SerialName("report_count") val reportCount: Int = 0,
    @SerialName("last_report_at") val lastReportAt: String? = null,
    @SerialName("my_pour") val myPour: DietPour? = null,
    @SerialName("distance_m") val distanceM: Double = 0.0,
) {
    fun count(pour: DietPour) = when (pour) {
        DietPour.DIET_COKE -> dietCokeCount
        DietPour.DIET_PEPSI -> dietPepsiCount
        DietPour.OTHER_DIET -> otherDietCount
        DietPour.NO_DIET -> noDietCount
    }

    val lastReport: Instant? get() = lastReportAt?.let { runCatching { Instant.parse(it) }.getOrNull() }
}

@Serializable
data class MyPlaceReport(
    @SerialName("place_id") val placeId: String,
    val name: String,
    val address: String? = null,
    val latitude: Double,
    val longitude: Double,
    val pour: DietPour,
    @SerialName("claimed_diet_coke") val claimedDietCoke: Boolean = false,
    val note: String? = null,
    @SerialName("updated_at") val updatedAt: String,
)

/** The guide's verdict on a place. Colors match iOS. */
enum class PlaceVerdict(val title: String, val color: Long) {
    ALLY("Ally", 0xFF34C759),
    IMPOSTER("Imposter", 0xFFAF52DE),
    PEPSI("Pepsi place", 0xFF007AFF),
    OTHER_COLA("Off-brand cola", 0xFFFF9500),
    NO_DIET("No diet cola", 0xFF8E8E93),
    MIXED("Mixed reports", 0xFFFF9500),
    SWITCHING("Switching", 0xFF30B0C7),
    UNKNOWN("Not reported yet", 0xFF8E8E93);

    companion object {
        fun from(pour: DietPour) = when (pour) {
            DietPour.DIET_COKE -> ALLY
            DietPour.DIET_PEPSI -> PEPSI
            DietPour.OTHER_DIET -> OTHER_COLA
            DietPour.NO_DIET -> NO_DIET
        }

        /**
         * Reports win over the chain's usual pour, unless they all predate a switch the
         * chain has since started. Half or more saying "called it Diet Coke, poured something
         * else" makes an imposter; otherwise a clear majority decides. Same rules as iOS.
         */
        fun from(place: GuidePlace?, chain: GuideChain?, today: LocalDate = LocalDate.now()): Pair<PlaceVerdict, Boolean> {
            if (place != null && place.reportCount > 0) {
                val start = chain?.switchStartDate
                val last = place.lastReport
                val predatesSwitch = start != null && !today.isBefore(start) && last != null &&
                    last.isBefore(start.atStartOfDay(java.time.ZoneId.systemDefault()).toInstant())
                if (!predatesSwitch) {
                    if (place.imposterCount * 2 >= place.reportCount) return IMPOSTER to false
                    val top = DietPour.entries.maxBy { place.count(it) }
                    if (place.count(top) * 2 > place.reportCount) return from(top) to false
                    return MIXED to false
                }
            }
            if (chain != null) {
                return when (val s = chain.status(today)) {
                    is GuideChain.Status.Pour -> from(s.pour) to true
                    is GuideChain.Status.Switching -> SWITCHING to true
                }
            }
            place?.chainDefault?.let { return from(it) to true }
            return UNKNOWN to false
        }
    }
}

/** Something you can look at in the guide: a map result, a reported place, or both once matched. */
data class GuideCandidate(
    val id: String,
    val name: String,
    val address: String?,
    val latitude: Double,
    val longitude: Double,
    val place: GuidePlace? = null,
    val chain: GuideChain? = null,
) {
    val verdict: Pair<PlaceVerdict, Boolean> get() = PlaceVerdict.from(place, chain)

    fun distanceTo(lat: Double, lng: Double) = distanceM(latitude, longitude, lat, lng)

    companion object {
        fun of(place: GuidePlace) = GuideCandidate(place.id, place.name, place.address, place.latitude, place.longitude, place)
    }
}

/** Great-circle distance in meters, same formula as the server. */
fun distanceM(lat1: Double, lng1: Double, lat2: Double, lng2: Double): Double {
    val r = 6_371_000.0
    val dLat = Math.toRadians(lat2 - lat1)
    val dLng = Math.toRadians(lng2 - lng1)
    val a = sin(dLat / 2).pow(2) + cos(Math.toRadians(lat1)) * cos(Math.toRadians(lat2)) * sin(dLng / 2).pow(2)
    return 2 * r * asin(sqrt(a))
}
