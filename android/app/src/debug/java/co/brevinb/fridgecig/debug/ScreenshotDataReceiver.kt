package co.brevinb.fridgecig.debug

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import co.brevinb.fridgecig.FridgeCigApp
import co.brevinb.fridgecig.data.DrinkEntryEntity
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkRating
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.DrinkType.*
import co.brevinb.fridgecig.model.SpecialEdition
import co.brevinb.fridgecig.model.StateCan
import co.brevinb.fridgecig.model.StateCanRecord
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import kotlin.random.Random

/**
 * Replaces all local data with the store-screenshot set, mirroring iOS
 * `ScreenshotDataManager`: a 14-day streak with three drinks today, a month of
 * older history and 24 America 250 state cans. Badges are earned for real by
 * the badge engine rather than hand-picked.
 *
 *   adb shell am broadcast -a co.brevinb.fridgecig.debug.SEED_SCREENSHOTS -p co.brevinb.fridgecig
 */
class ScreenshotDataReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        val c = FridgeCigApp.instance.container
        c.scope.launch {
            try {
                val zone = ZoneId.systemDefault()
                val today = LocalDate.now(zone)
                val now = java.time.Instant.now()
                val rng = Random(250)
                val entries = mutableListOf<DrinkEntry>()

                fun add(day: Int, type: DrinkType, h: Int, m: Int, brand: BeverageBrand = BeverageBrand.DIET_COKE,
                        edition: SpecialEdition? = null, state: String? = null, rating: DrinkRating? = null, note: String? = null) {
                    val ts = today.minusDays(day.toLong()).atTime(LocalTime.of(h, m)).atZone(zone).toInstant()
                    // Never in the future: it would trip the rate limit and look wrong in History.
                    if (ts.isAfter(now)) return
                    entries += DrinkEntry(type = type, brand = brand, timestamp = ts, specialEdition = edition,
                        stateCode = state, rating = rating, note = note, createdAt = ts)
                }

                val recent: List<List<Triple<DrinkType, Int, Int>>> = listOf(
                    listOf(Triple(REGULAR_CAN, 9, 30), Triple(MCDONALDS_MEDIUM, 12, 15), Triple(BOTTLE_20OZ, 16, 45)),
                    listOf(Triple(REGULAR_CAN, 8, 0), Triple(FOUNTAIN_MEDIUM, 13, 30)),
                    listOf(Triple(TALL_CAN, 10, 15), Triple(CHICKFILA_MEDIUM, 12, 0), Triple(REGULAR_CAN, 18, 30)),
                    listOf(Triple(REGULAR_CAN, 9, 0), Triple(MCDONALDS_LARGE, 14, 0)),
                    listOf(Triple(BOTTLE_20OZ, 11, 30), Triple(REGULAR_CAN, 17, 0)),
                    listOf(Triple(REGULAR_CAN, 8, 45), Triple(FOUNTAIN_LARGE, 12, 30), Triple(MINI_CAN, 20, 0)),
                    listOf(Triple(CHICKFILA_LARGE, 13, 0), Triple(REGULAR_CAN, 19, 30)),
                    listOf(Triple(REGULAR_CAN, 9, 15), Triple(MCDONALDS_MEDIUM, 12, 45), Triple(BOTTLE_20OZ, 16, 0)),
                    listOf(Triple(TALL_CAN, 10, 0), Triple(REGULAR_CAN, 15, 30)),
                    listOf(Triple(REGULAR_CAN, 8, 30), Triple(FOUNTAIN_MEDIUM, 13, 15), Triple(REGULAR_CAN, 18, 0)),
                    listOf(Triple(MCDONALDS_LARGE, 12, 0), Triple(MINI_CAN, 17, 30)),
                    listOf(Triple(REGULAR_CAN, 9, 0), Triple(CHICKFILA_MEDIUM, 13, 0), Triple(BOTTLE_20OZ, 19, 0)),
                    listOf(Triple(REGULAR_CAN, 10, 30), Triple(FOUNTAIN_LARGE, 14, 15)),
                    listOf(Triple(BOTTLE_20OZ, 8, 0), Triple(REGULAR_CAN, 12, 30), Triple(REGULAR_CAN, 17, 45)),
                )
                recent.forEachIndexed { day, drinks ->
                    drinks.forEachIndexed { i, (type, h, m) ->
                        val brand = if ((day + i) % 5 == 4) BeverageBrand.COKE_ZERO else BeverageBrand.DIET_COKE
                        add(day, type, h, m, brand, rating = if (type == MCDONALDS_MEDIUM || type == MCDONALDS_LARGE) DrinkRating.TRANSCENDENT else null)
                    }
                }

                val older = listOf(REGULAR_CAN, BOTTLE_20OZ, MCDONALDS_MEDIUM, FOUNTAIN_MEDIUM, TALL_CAN)
                for (day in 15 until 45) {
                    if (day % 3 == 0) continue
                    repeat(rng.nextInt(1, 4)) { i -> add(day, older[i % older.size], listOf(9, 12, 15, 18)[i % 4], rng.nextInt(0, 60)) }
                }

                // 24 state cans, collected as America 250 mini cans over the last six weeks.
                val states = StateCan.all.map { it.code }.shuffled(rng).take(24)
                states.forEachIndexed { i, code ->
                    add(15 + i, MINI_CAN, 20, 15, edition = SpecialEdition.AMERICA_250, state = code)
                }

                c.drinks.deleteAll()
                c.settings.clearAll()
                c.settings.completeOnboarding()
                c.settings.markDrinkUpsellShown() // keep the Pro banner out of the shots
                c.database.drinkEntryDao().insertAll(entries.map { DrinkEntryEntity.from(it) })
                entries.filter { it.stateCode != null }.forEach { e ->
                    c.settings.updateStateCan(e.stateCode!!) {
                        StateCanRecord(collectedAtEpochMs = e.timestamp.toEpochMilli(), photos = emptyList())
                    }
                }
                c.drinks.afterChange()
                Log.i("ScreenshotData", "Seeded ${entries.size} drinks, ${states.size} state cans")
            } catch (t: Throwable) {
                Log.e("ScreenshotData", "Seeding failed", t)
            } finally {
                pending.finish()
            }
        }
    }
}
