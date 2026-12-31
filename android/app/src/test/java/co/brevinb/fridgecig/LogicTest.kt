package co.brevinb.fridgecig

import co.brevinb.fridgecig.logic.BadgeEngine
import co.brevinb.fridgecig.logic.DrinkStats
import co.brevinb.fridgecig.logic.EntryValidator
import co.brevinb.fridgecig.logic.Streaks
import co.brevinb.fridgecig.model.BadgeDefinitions
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.SpecialEdition
import co.brevinb.fridgecig.model.Volume
import co.brevinb.fridgecig.model.isStateCanEligible
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.Locale

class LogicTest {
    private val zone: ZoneId = ZoneOffset.UTC
    private val today = LocalDate.of(2026, 12, 4)

    private fun at(date: LocalDate, hour: Int, minute: Int = 0, type: DrinkType = DrinkType.REGULAR_CAN,
                   brand: BeverageBrand = BeverageBrand.DIET_COKE, edition: SpecialEdition? = null) =
        DrinkEntry(type = type, brand = brand, specialEdition = edition,
            timestamp = LocalDateTime.of(date, java.time.LocalTime.of(hour, minute)).toInstant(ZoneOffset.UTC))

    // Streaks

    @Test fun streakCountsConsecutiveDaysEndingToday() {
        val entries = (0..4).map { at(today.minusDays(it.toLong()), 12) }
        assertEquals(5, Streaks.streakDays(entries, emptySet(), today, zone))
    }

    @Test fun streakIsZeroWhenTodayMissing() {
        val entries = (1..3).map { at(today.minusDays(it.toLong()), 12) }
        assertEquals(0, Streaks.streakDays(entries, emptySet(), today, zone))
        assertEquals(3, Streaks.streakThroughYesterday(entries, emptySet(), today, zone))
    }

    @Test fun frozenDayBridgesTheGap() {
        val entries = listOf(at(today, 9), at(today.minusDays(2), 9))
        val frozen = setOf(today.minusDays(1).toString())
        assertEquals(3, Streaks.streakDays(entries, frozen, today, zone))
        assertTrue(Streaks.streakIncludesFreeze(3, frozen, today))
    }

    @Test fun autoFreezeOnlyWhenStreakWasAlive() {
        val alive = listOf(at(today.minusDays(2), 9))
        assertEquals(today.minusDays(1).toString(), Streaks.freezeToAutoUse(alive, emptySet(), 1, today, zone))
        assertNull(Streaks.freezeToAutoUse(alive, emptySet(), 0, today, zone))
        val dead = listOf(at(today.minusDays(5), 9))
        assertNull(Streaks.freezeToAutoUse(dead, emptySet(), 3, today, zone))
        val loggedYesterday = listOf(at(today.minusDays(1), 9))
        assertNull(Streaks.freezeToAutoUse(loggedYesterday, emptySet(), 3, today, zone))
    }

    // Validation

    @Test fun rateLimitBlocksWithinTwoMinutesButNotFutureEntries() {
        val now = Instant.parse("2026-12-04T12:00:00Z")
        assertFalse(EntryValidator.canAddEntry(now.minusSeconds(60), now).isValid)
        assertTrue(EntryValidator.canAddEntry(now.minusSeconds(121), now).isValid)
        assertTrue(EntryValidator.canAddEntry(now.plusSeconds(600), now).isValid)
    }

    @Test fun timestampBounds() {
        val now = Instant.parse("2026-12-04T12:00:00Z")
        assertFalse(EntryValidator.validateTimestamp(now.plusSeconds(6 * 60), now).isValid)
        assertFalse(EntryValidator.validateTimestamp(now.minusSeconds(25 * 3600), now).isValid)
        assertTrue(EntryValidator.validateTimestamp(now.minusSeconds(23 * 3600), now).isValid)
    }

    @Test fun ounceBounds() {
        assertFalse(EntryValidator.validateOunces(0.5, false).isValid)
        assertFalse(EntryValidator.validateOunces(129.0, false).isValid)
        assertTrue(EntryValidator.validateOunces(12.0, false).isValid)
    }

    // Badges

    @Test fun firstSipAndEditionBadges() {
        val earned = BadgeEngine.earnedBadgeIds(listOf(at(today, 12, edition = SpecialEdition.CHERRY_FLOAT)), 1, zone = zone)
        assertTrue("first_sip" in earned)
        assertTrue("special_cherry_float" in earned)
        assertTrue("lunch_break" in earned)
        assertFalse("getting_started" in earned)
    }

    @Test fun specialEditionBadgeIdsMatchIos() {
        assertEquals("special_fifa_world_cup_2026", SpecialEdition.FIFA_2026.badgeId)
        assertEquals("special_k-wave", SpecialEdition.K_WAVE.badgeId)
        // Shown as "Diet Coke Lime", but the saved value and badge id must not move.
        assertEquals("Diet Coke Lime", SpecialEdition.RETRO_LIME.toBadge().title)
        assertEquals("Retro Lime", SpecialEdition.RETRO_LIME.raw)
        assertEquals("special_retro_lime", SpecialEdition.RETRO_LIME.badgeId)
        assertTrue(BadgeDefinitions.byId.containsKey("special_america_250"))
    }

    @Test fun timeOfDayAndDailyCountBadges() {
        val day = LocalDate.of(2026, 12, 2)
        val entries = listOf(at(day, 2), at(day, 7, 30), at(day, 8, 0), at(day, 13), at(day, 22, 30))
        val earned = BadgeEngine.earnedBadgeIds(entries, 0, zone = zone)
        listOf("night_owl", "early_bird", "speedrunner", "breakfast_of_champions", "dessert_drink",
            "double_fisting", "triple_threat", "dc_bender", "no_judgement", "all_nighter").forEach {
            assertTrue("expected $it", it in earned)
        }
        assertFalse("absolute_unit" in earned)
    }

    @Test fun creatureOfHabitNeedsSameHourThreeDaysRunning() {
        val e = (0..2).map { at(today.minusDays(it.toLong()), 15, it * 10) }
        assertTrue("creature_of_habit" in BadgeEngine.earnedBadgeIds(e, 3, zone = zone))
        val gap = listOf(at(today, 15), at(today.minusDays(1), 15), at(today.minusDays(3), 15))
        assertFalse("creature_of_habit" in BadgeEngine.earnedBadgeIds(gap, 2, zone = zone))
    }

    @Test fun thanksgivingIsFourthThursday() {
        val thanksgiving2026 = LocalDate.of(2026, 11, 26)
        assertTrue("turkey_and_dc" in BadgeEngine.earnedBadgeIds(listOf(at(thanksgiving2026, 15)), 1, zone = zone))
        assertFalse("turkey_and_dc" in BadgeEngine.earnedBadgeIds(listOf(at(LocalDate.of(2026, 11, 19), 15)), 1, zone = zone))
    }

    @Test fun stateCanBadges() {
        assertTrue("state_cans_half" in BadgeEngine.earnedBadgeIds(emptyList(), 0, 26, zone))
        assertFalse("state_cans_all" in BadgeEngine.earnedBadgeIds(emptyList(), 0, 51, zone))
        assertTrue("state_cans_all" in BadgeEngine.earnedBadgeIds(emptyList(), 0, 52, zone))
    }

    @Test fun stateCansAreMiniCanOnly() {
        assertTrue(isStateCanEligible(SpecialEdition.AMERICA_250, DrinkType.MINI_CAN))
        assertFalse(isStateCanEligible(SpecialEdition.AMERICA_250, DrinkType.REGULAR_CAN))
        assertFalse(isStateCanEligible(SpecialEdition.CHERRY_FLOAT, DrinkType.MINI_CAN))
    }

    // Stats & volume

    @Test fun statsWindows() {
        val entries = listOf(at(today, 9), at(today, 10, type = DrinkType.MINI_CAN), at(today.minusDays(1), 9), at(today.minusDays(40), 9))
        val s = DrinkStats.from(entries, today, zone, Locale.US)
        assertEquals(2, s.todayCount)
        assertEquals(19.5, s.todayOunces, 0.001)
        assertEquals(4, s.allTimeCount)
        assertEquals(7, s.last7Days.size)
        assertEquals(today, s.last7Days.last().first)
        assertEquals(DrinkType.REGULAR_CAN, s.mostPopularType)
    }

    @Test fun volumeFormatting() {
        Locale.setDefault(Locale.US)
        assertEquals("12 oz", Volume.drink(12.0, false))
        assertEquals("7.5 oz", Volume.drink(7.5, false))
        assertEquals("355 mL", Volume.drink(12.0, true))
        assertEquals("32.1 L", Volume.total(1086.0, true))
        assertEquals(12.0, Volume.ouncesFromInput("12,0", false)!!, 0.0001)
        assertEquals(12.0, Volume.ouncesFromInput("354.882", true)!!, 0.001)
    }

    @Test fun rawValuesRoundTrip() {
        DrinkType.entries.forEach { assertEquals(it, DrinkType.fromRaw(it.raw)) }
        SpecialEdition.entries.forEach { assertEquals(it, SpecialEdition.fromRaw(it.raw)) }
        assertNull(SpecialEdition.fromRaw("Some Future Edition"))
        assertEquals(BeverageBrand.DIET_COKE, BeverageBrand.fromRaw(null))
    }
}
