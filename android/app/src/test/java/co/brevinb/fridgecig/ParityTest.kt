package co.brevinb.fridgecig

import co.brevinb.fridgecig.guide.DietPour
import co.brevinb.fridgecig.guide.GuideChain
import co.brevinb.fridgecig.guide.GuidePlace
import co.brevinb.fridgecig.guide.PlaceVerdict
import co.brevinb.fridgecig.logic.Pricing
import co.brevinb.fridgecig.logic.RegularCokeShame
import co.brevinb.fridgecig.logic.SpendingSummary
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.ui.DeepLinks
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class ParityTest {
    private val today = LocalDate.of(2026, 12, 20)

    private fun place(diet: Int = 0, pepsi: Int = 0, imposter: Int = 0, last: String? = "2026-12-01T00:00:00Z") = GuidePlace(
        id = "p", name = "Somewhere", latitude = 0.0, longitude = 0.0,
        dietCokeCount = diet, dietPepsiCount = pepsi, imposterCount = imposter,
        reportCount = diet + pepsi, lastReportAt = last,
    )

    // Chain matching

    @Test fun chainMatchesWholeLeadingWords() {
        val amc = GuideChain(id = "amc", name = "AMC", defaultPour = DietPour.DIET_COKE)
        assertTrue(amc.matches("AMC Dine-In Theatres"))
        assertFalse(amc.matches("Amchi Grill"))
        val mcd = GuideChain(id = "mcdonalds", name = "McDonald's", defaultPour = DietPour.DIET_COKE)
        assertTrue(mcd.matches("McDonald’s"))
        assertTrue(mcd.matches("Mc Donalds"))
        assertEquals("mcdonalds", GuideChain.squash("McDonald’s"))
    }

    // Verdicts

    @Test fun reportsBeatChainDefault() {
        val chain = GuideChain(id = "x", name = "X", defaultPour = DietPour.DIET_PEPSI)
        assertEquals(PlaceVerdict.ALLY to false, PlaceVerdict.from(place(diet = 3), chain, today))
        assertEquals(PlaceVerdict.PEPSI to true, PlaceVerdict.from(null, chain, today))
    }

    @Test fun halfImposterReportsMakeAnImposter() {
        assertEquals(PlaceVerdict.IMPOSTER, PlaceVerdict.from(place(pepsi = 2, imposter = 1), null, today).first)
    }

    @Test fun splitReportsAreMixed() {
        assertEquals(PlaceVerdict.MIXED, PlaceVerdict.from(place(diet = 1, pepsi = 1), null, today).first)
    }

    @Test fun reportsBeforeASwitchDefer() {
        val chain = GuideChain(id = "x", name = "X", defaultPour = DietPour.DIET_COKE,
            switchPour = DietPour.DIET_PEPSI, switchStarts = "2026-12-10")
        assertEquals(PlaceVerdict.SWITCHING to true, PlaceVerdict.from(place(diet = 4), chain, today))
        val ended = chain.copy(switchEnds = "2026-12-15")
        assertEquals(PlaceVerdict.PEPSI to true, PlaceVerdict.from(place(diet = 4), ended, today))
    }

    @Test fun nothingKnownIsUnknown() {
        assertEquals(PlaceVerdict.UNKNOWN to false, PlaceVerdict.from(null, null, today))
    }

    // Invite links

    @Test fun friendCodesAreEightCharacters() {
        assertEquals("ABCD1234", DeepLinks.cleanCode("abcd-1234"))
        assertNull(DeepLinks.cleanCode("ABC123"))
        assertNull(DeepLinks.cleanCode(null))
    }

    // Spending

    @Test fun priceParsing() {
        assertEquals(2.5, Pricing.parse("2,50")!!, 0.001)
        assertEquals(2.5, Pricing.parse("$2.50")!!, 0.001)
        assertEquals(1234.5, Pricing.parse("1,234.50")!!, 0.001)
        assertNull(Pricing.parse("0"))
        assertNull(Pricing.parse(""))
    }

    @Test fun perDrinkPriceOverridesDefault() {
        val prices = mapOf(DrinkType.REGULAR_CAN.raw to 1.0)
        val entries = listOf(
            DrinkEntry(type = DrinkType.REGULAR_CAN),
            DrinkEntry(type = DrinkType.REGULAR_CAN, price = 3.0),
            DrinkEntry(type = DrinkType.entries.first { it != DrinkType.REGULAR_CAN && it.raw !in prices }),
        )
        val s = SpendingSummary.from(entries, prices)
        assertEquals(4.0, s.total, 0.001)
        assertEquals(2, s.pricedCount)
        assertEquals(1, s.unpricedCount)
    }

    // Regular Coke

    @Test fun regularCokeNeverCounts() {
        assertFalse(BeverageBrand.REGULAR_COKE.countsTowardStats)
        assertFalse(BeverageBrand.REGULAR_COKE in BeverageBrand.loyal)
        assertTrue(BeverageBrand.DIET_COKE.countsTowardStats)
    }

    @Test fun strayVerdictIgnoresCaseAndDashes() {
        // iPhone writes UUIDs in capitals; both apps must land on the same line.
        val id = "3f2504e0-4f89-41d3-9a0c-0305e82c3301"
        assertEquals(RegularCokeShame.verdict(id), RegularCokeShame.verdict(id.uppercase()))
        val sum = id.filter { it != '-' }.sumOf { it.digitToInt(16) }
        assertEquals(RegularCokeShame.verdicts[sum % RegularCokeShame.verdicts.size], RegularCokeShame.verdict(id))
    }
}
