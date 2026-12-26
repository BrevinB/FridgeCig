package co.brevinb.fridgecig.guide

import co.brevinb.fridgecig.Telemetry
import android.util.Log
import co.brevinb.fridgecig.social.SocialService
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.postgrest.rpc
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

/**
 * The Restaurant Guide: crowd reports from Supabase (shared with iPhone) plus
 * restaurants from OpenStreetMap, which stands in for Apple Maps on Android.
 * The server matches places by location and name, so reports from either phone
 * land on the same place.
 */
class GuideService(private val social: SocialService) {
    private val client get() = social.client
    private val json = Json { ignoreUnknownKeys = true }

    private val _chains = MutableStateFlow<List<GuideChain>>(emptyList())
    val chains: StateFlow<List<GuideChain>> = _chains.asStateFlow()

    /** Reported places around the last loaded point. */
    private val _nearby = MutableStateFlow<List<GuidePlace>>(emptyList())
    val nearby: StateFlow<List<GuidePlace>> = _nearby.asStateFlow()

    /** OpenStreetMap restaurants around the last loaded point, reported or not. */
    private val _restaurants = MutableStateFlow<List<GuideCandidate>>(emptyList())
    val restaurants: StateFlow<List<GuideCandidate>> = _restaurants.asStateFlow()

    private val _loading = MutableStateFlow(false)
    val loading: StateFlow<Boolean> = _loading.asStateFlow()

    private val _error = MutableStateFlow<String?>(null)
    val error: StateFlow<String?> = _error.asStateFlow()

    private var lastNearby: Pair<Double, Double>? = null
    private var lastRestaurants: Pair<Double, Double>? = null

    suspend fun loadChains() {
        if (_chains.value.isNotEmpty() || social.ensureSession() == null) return
        runCatching { _chains.value = client.from("chains").select().decodeList<GuideChain>() }
            .onFailure { Log.w(TAG, "chains failed", it) }
    }

    fun chainFor(name: String): GuideChain? = _chains.value.filter { it.matches(name) }.maxByOrNull { it.name.length }
    fun chain(id: String?): GuideChain? = id?.let { i -> _chains.value.firstOrNull { it.id == i } }

    suspend fun loadAround(lat: Double, lng: Double, force: Boolean = false) = coroutineScope {
        val a = async { loadNearby(lat, lng, force = force) }
        val b = async { loadRestaurants(lat, lng, force = force) }
        a.await(); b.await()
    }

    /** Reported places around a point (8 km by default). */
    suspend fun loadNearby(lat: Double, lng: Double, radiusM: Double = 8000.0, force: Boolean = false) {
        lastNearby?.let { (la, ln) -> if (!force && distanceM(la, ln, lat, lng) < 500) return }
        if (social.ensureSession() == null) {
            _error.value = "Couldn't reach the guide. Check your connection."
            return
        }
        _loading.value = true
        try {
            _nearby.value = client.postgrest.rpc("nearby_places", NearbyParams(lat, lng, radiusM)).decodeList<GuidePlace>()
            lastNearby = lat to lng
            _error.value = null
        } catch (e: Exception) {
            Log.w(TAG, "nearby failed", e)
            _error.value = "Couldn't load nearby reports."
        } finally {
            _loading.value = false
        }
    }

    /**
     * Restaurants OpenStreetMap knows about around a point, no search needed.
     * Photon (Komoot) first; the public Overpass servers as a fallback, since they're often busy.
     */
    suspend fun loadRestaurants(lat: Double, lng: Double, radiusM: Double = 1500.0, force: Boolean = false) {
        lastRestaurants?.let { (la, ln) -> if (!force && distanceM(la, ln, lat, lng) < 300) return }
        val found = photonNearby(lat, lng, radiusM) ?: overpassNearby(lat, lng, radiusM) ?: return
        _restaurants.value = found
        lastRestaurants = lat to lng
    }

    private suspend fun photonNearby(lat: Double, lng: Double, radiusM: Double): List<GuideCandidate>? {
        val tags = POI_TAGS.joinToString("") { "&osm_tag=$it" }
        val body = runCatching {
            http("https://photon.komoot.io/reverse?lat=$lat&lon=$lng&radius=${radiusM / 1000}&limit=80$tags")
        }.onFailure { Log.w(TAG, "photon nearby failed", it) }.getOrNull() ?: return null
        return parsePhoton(body)?.takeIf { it.isNotEmpty() }
    }

    private suspend fun overpassNearby(lat: Double, lng: Double, radiusM: Double): List<GuideCandidate>? {
        val r = radiusM.toInt()
        val query = """
            [out:json][timeout:15];
            (
              nwr(around:$r,$lat,$lng)["amenity"~"^(restaurant|fast_food|cafe|cinema|food_court|pub|bar|ice_cream|fuel)$"]["name"];
              nwr(around:$r,$lat,$lng)["shop"~"^(convenience|supermarket)$"]["name"];
            );
            out center 120;
        """.trimIndent()
        for (server in OVERPASS) {
            val body = runCatching { http(server, post = "data=" + URLEncoder.encode(query, "UTF-8")) }
                .onFailure { Log.w(TAG, "overpass failed: $server", it) }.getOrNull() ?: continue
            // Busy servers answer 200 with an HTML error page.
            val elements = runCatching { json.parseToJsonElement(body).jsonObject["elements"]?.jsonArray }.getOrNull() ?: continue
            return elements.mapNotNull { osmCandidate(it.jsonObject) }
        }
        return null
    }

    /** Photon answers GeoJSON features with OSM properties. */
    private fun parsePhoton(body: String): List<GuideCandidate>? {
        val features = runCatching { json.parseToJsonElement(body).jsonObject["features"]?.jsonArray }.getOrNull() ?: return null
        return features.mapNotNull { f ->
            val o = f.jsonObject
            val props = o["properties"]?.jsonObject ?: return@mapNotNull null
            fun prop(k: String) = props[k]?.jsonPrimitive?.contentOrNull
            val name = prop("name") ?: return@mapNotNull null
            val coords = o["geometry"]?.jsonObject?.get("coordinates")?.jsonArray ?: return@mapNotNull null
            val lng = coords.getOrNull(0)?.jsonPrimitive?.doubleOrNull ?: return@mapNotNull null
            val lat = coords.getOrNull(1)?.jsonPrimitive?.doubleOrNull ?: return@mapNotNull null
            val street = listOfNotNull(prop("housenumber"), prop("street")).joinToString(" ")
            val address = listOf(street, prop("city") ?: prop("district")).filter { !it.isNullOrBlank() }.joinToString(", ").ifBlank { null }
            GuideCandidate("osm:${prop("osm_type")}:${prop("osm_id")}", name, address, lat, lng)
        }
    }

    /** Search by name or address (Photon, then Nominatim), biased toward [nearLat],[nearLng]. */
    suspend fun search(text: String, nearLat: Double?, nearLng: Double?): List<GuideCandidate> {
        val q = text.trim().takeIf { it.length >= 2 } ?: return emptyList()
        // Photon first: it's built for place names and ranks results near you.
        val bias = if (nearLat != null && nearLng != null) "&lat=$nearLat&lon=$nearLng" else ""
        runCatching { http("https://photon.komoot.io/api/?limit=15&q=" + URLEncoder.encode(q, "UTF-8") + bias) }
            .onFailure { Log.w(TAG, "photon search failed", it) }.getOrNull()
            ?.let(::parsePhoton)?.takeIf { it.isNotEmpty() }
            ?.let { found -> return found.map(::resolve) }
        val view = if (nearLat != null && nearLng != null) {
            "&viewbox=${nearLng - 0.3},${nearLat + 0.3},${nearLng + 0.3},${nearLat - 0.3}"
        } else ""
        val body = runCatching {
            http("https://nominatim.openstreetmap.org/search?format=jsonv2&addressdetails=1&limit=15&q=" +
                URLEncoder.encode(q, "UTF-8") + view)
        }.onFailure { Log.w(TAG, "search failed", it) }.getOrNull() ?: return emptyList()
        val results = runCatching { json.parseToJsonElement(body) as JsonArray }.getOrNull() ?: return emptyList()
        return results.mapNotNull { el ->
            val o = el.jsonObject
            val lat = o["lat"]?.jsonPrimitive?.contentOrNull?.toDoubleOrNull() ?: return@mapNotNull null
            val lng = o["lon"]?.jsonPrimitive?.contentOrNull?.toDoubleOrNull() ?: return@mapNotNull null
            val display = o["display_name"]?.jsonPrimitive?.contentOrNull.orEmpty()
            val name = o["name"]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotBlank() } ?: display.substringBefore(",")
            val addr = o["address"] as? JsonObject
            val address = listOfNotNull(
                addr?.get("house_number")?.jsonPrimitive?.contentOrNull,
                addr?.get("road")?.jsonPrimitive?.contentOrNull,
                (addr?.get("city") ?: addr?.get("town") ?: addr?.get("village"))?.jsonPrimitive?.contentOrNull,
            ).joinToString(" ").ifBlank { display.substringAfter(", ", "").take(120) }.ifBlank { null }
            resolve(GuideCandidate("osm:${o["osm_type"]?.jsonPrimitive?.contentOrNull}:${o["osm_id"]?.jsonPrimitive?.longOrNull}", name, address, lat, lng))
        }
    }

    /**
     * Everything around a point, closest first: OpenStreetMap restaurants matched to
     * their reports and chain, plus reported places the map didn't return.
     */
    fun candidates(lat: Double, lng: Double, limit: Int = 60): List<GuideCandidate> {
        val resolved = _restaurants.value.map(::resolve)
        val matched = resolved.mapNotNull { it.place?.id }.toSet()
        val reportedOnly = _nearby.value.filter { it.id !in matched }.map { resolve(GuideCandidate.of(it)) }
        return (resolved + reportedOnly).sortedBy { it.distanceTo(lat, lng) }.take(limit)
    }

    /** The restaurant you're probably standing in, if one is close enough. */
    fun here(lat: Double, lng: Double): GuideCandidate? =
        candidates(lat, lng, 1).firstOrNull()?.takeIf { it.distanceTo(lat, lng) <= 60 }

    /** Pairs a map result with a reported place within 120 m sharing its name, and finds the chain. */
    fun resolve(candidate: GuideCandidate): GuideCandidate {
        var c = candidate
        val placeId = c.place?.id
        if (placeId != null) {
            _nearby.value.firstOrNull { it.id == placeId }?.let { c = c.copy(place = it) }
        } else {
            val key = GuideChain.squash(c.name)
            c = c.copy(place = _nearby.value
                .filter {
                    val other = GuideChain.squash(it.name)
                    distanceM(it.latitude, it.longitude, c.latitude, c.longitude) < 120 &&
                        (other.startsWith(key) || key.startsWith(other))
                }
                .minByOrNull { it.distanceM })
        }
        if (c.chain == null) c = c.copy(chain = chain(c.place?.chainId) ?: chainFor(c.name))
        return c
    }

    /** Saves (or changes) your report and refreshes the counts. Returns the place id. */
    suspend fun submitReport(candidate: GuideCandidate, pour: DietPour, claimedDietCoke: Boolean = false, note: String? = null, source: String = "guide"): String {
        social.ensureSession() ?: throw IllegalStateException(OFFLINE)
        val id = client.postgrest.rpc(
            "submit_place_report",
            SubmitParams(
                p_name = candidate.name,
                p_latitude = candidate.latitude,
                p_longitude = candidate.longitude,
                p_pour = pour.raw,
                p_claimed_diet_coke = pour != DietPour.DIET_COKE && claimedDietCoke,
                p_address = candidate.address,
                p_note = note?.trim()?.takeIf { it.isNotEmpty() },
            ),
        ).data.trim().trim('"')
        Telemetry.restaurantReported(pour.raw, source)
        loadNearby(candidate.latitude, candidate.longitude, force = true)
        return id
    }

    /** Takes back your report (row-level security limits deletes to your own). */
    suspend fun deleteMyReport(placeId: String, lat: Double, lng: Double) {
        social.ensureSession() ?: throw IllegalStateException(OFFLINE)
        client.from("place_reports").delete { filter { eq("place_id", placeId) } }
        loadNearby(lat, lng, force = true)
    }

    suspend fun myReports(): List<MyPlaceReport> {
        social.ensureSession() ?: throw IllegalStateException(OFFLINE)
        return client.postgrest.rpc("my_place_reports").decodeList<MyPlaceReport>()
    }

    private fun osmCandidate(o: JsonObject): GuideCandidate? {
        val tags = o["tags"]?.jsonObject ?: return null
        val name = tags["name"]?.jsonPrimitive?.contentOrNull ?: return null
        val center = o["center"]?.jsonObject
        val lat = (o["lat"] ?: center?.get("lat"))?.jsonPrimitive?.doubleOrNull ?: return null
        val lng = (o["lon"] ?: center?.get("lon"))?.jsonPrimitive?.doubleOrNull ?: return null
        val address = listOfNotNull(
            tags["addr:housenumber"]?.jsonPrimitive?.contentOrNull,
            tags["addr:street"]?.jsonPrimitive?.contentOrNull,
            tags["addr:city"]?.jsonPrimitive?.contentOrNull,
        ).joinToString(" ").ifBlank { null }
        return GuideCandidate("osm:${o["type"]?.jsonPrimitive?.contentOrNull}:${o["id"]?.jsonPrimitive?.longOrNull}", name, address, lat, lng)
    }

    private suspend fun http(url: String, post: String? = null): String = withContext(Dispatchers.IO) {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.connectTimeout = 10_000
            conn.readTimeout = 20_000
            // OpenStreetMap's usage policies ask apps to identify themselves.
            conn.setRequestProperty("User-Agent", USER_AGENT)
            conn.setRequestProperty("Accept", "application/json")
            if (post != null) {
                conn.requestMethod = "POST"
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                conn.outputStream.use { it.write(post.toByteArray()) }
            }
            if (conn.responseCode !in 200..299) error("HTTP ${conn.responseCode}")
            conn.inputStream.bufferedReader().use { it.readText() }
        } finally {
            conn.disconnect()
        }
    }

    @Serializable
    private data class NearbyParams(val p_latitude: Double, val p_longitude: Double, val p_radius_m: Double)

    @Serializable
    private data class SubmitParams(
        val p_name: String,
        val p_latitude: Double,
        val p_longitude: Double,
        val p_pour: String,
        val p_claimed_diet_coke: Boolean,
        val p_address: String? = null,
        val p_apple_place_id: String? = null,
        val p_google_place_id: String? = null,
        val p_note: String? = null,
    )

    companion object {
        private const val TAG = "FridgeCigGuide"
        const val OFFLINE = "Couldn't reach the guide. Check your connection."
        private const val USER_AGENT = "FridgeCig-Android (https://brevinb.github.io/FridgeCig-Legal/)"
        /** How far from you free users can browse; Pro browses anywhere. Matches iOS. */
        const val FREE_RADIUS_M = 40_000.0
        private val POI_TAGS = listOf(
            "amenity:restaurant", "amenity:fast_food", "amenity:cafe", "amenity:cinema", "amenity:food_court",
            "amenity:pub", "amenity:bar", "amenity:ice_cream", "amenity:fuel", "shop:convenience", "shop:supermarket",
        )
        private val OVERPASS = listOf(
            "https://overpass-api.de/api/interpreter",
            "https://overpass.private.coffee/api/interpreter",
            "https://overpass.kumi.systems/api/interpreter",
        )
    }
}
