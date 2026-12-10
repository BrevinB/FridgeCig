package co.brevinb.fridgecig.model

import java.time.Instant

data class StateCan(val code: String, val name: String, val symbol: String) {
    companion object {
        val all = listOf(
            StateCan("AL", "Alabama", "Yellowhammer"), StateCan("AK", "Alaska", "Northern Lights"),
            StateCan("AZ", "Arizona", "Grand Canyon"), StateCan("AR", "Arkansas", "Diamond State"),
            StateCan("CA", "California", "Golden Gate"), StateCan("CO", "Colorado", "Rocky Mountains"),
            StateCan("CT", "Connecticut", "Charter Oak"), StateCan("DE", "Delaware", "First State"),
            StateCan("DC", "D.C.", "Capitol Dome"), StateCan("FL", "Florida", "Sunshine State"),
            StateCan("GA", "Georgia", "Peach State"), StateCan("HI", "Hawaii", "Aloha State"),
            StateCan("ID", "Idaho", "Gem State"), StateCan("IL", "Illinois", "Land of Lincoln"),
            StateCan("IN", "Indiana", "Hoosier State"), StateCan("IA", "Iowa", "Hawkeye State"),
            StateCan("KS", "Kansas", "Sunflower State"), StateCan("KY", "Kentucky", "Bluegrass State"),
            StateCan("LA", "Louisiana", "Pelican State"), StateCan("ME", "Maine", "Pine Tree State"),
            StateCan("MD", "Maryland", "Old Line State"), StateCan("MA", "Massachusetts", "Bay State"),
            StateCan("MI", "Michigan", "Great Lakes"), StateCan("MN", "Minnesota", "North Star"),
            StateCan("MS", "Mississippi", "Magnolia State"), StateCan("MO", "Missouri", "Show-Me State"),
            StateCan("MT", "Montana", "Big Sky"), StateCan("NE", "Nebraska", "Cornhusker State"),
            StateCan("NV", "Nevada", "Silver State"), StateCan("NH", "New Hampshire", "Granite State"),
            StateCan("NJ", "New Jersey", "Garden State"), StateCan("NM", "New Mexico", "Land of Enchantment"),
            StateCan("NY", "New York", "Empire State"), StateCan("NC", "North Carolina", "Tar Heel State"),
            StateCan("ND", "North Dakota", "Peace Garden"), StateCan("OH", "Ohio", "Buckeye State"),
            StateCan("OK", "Oklahoma", "Sooner State"), StateCan("OR", "Oregon", "Beaver State"),
            StateCan("PA", "Pennsylvania", "Keystone State"), StateCan("PR", "Puerto Rico", "Isla del Encanto"),
            StateCan("RI", "Rhode Island", "Ocean State"), StateCan("SC", "South Carolina", "Palmetto State"),
            StateCan("SD", "South Dakota", "Mount Rushmore"), StateCan("TN", "Tennessee", "Volunteer State"),
            StateCan("TX", "Texas", "Lone Star"), StateCan("UT", "Utah", "Beehive State"),
            StateCan("VT", "Vermont", "Green Mountain"), StateCan("VA", "Virginia", "Old Dominion"),
            StateCan("WA", "Washington", "Evergreen State"), StateCan("WV", "West Virginia", "Mountain State"),
            StateCan("WI", "Wisconsin", "Badger State"), StateCan("WY", "Wyoming", "Equality State"),
        )
        val byCode: Map<String, StateCan> = all.associateBy { it.code }
    }
}

/**
 * One state's collection state. Kept as a single last-writer-wins record (like iOS)
 * so an uncollect isn't resurrected by a later merge. collectedAt == null and no
 * photos is a tombstone.
 */
@kotlinx.serialization.Serializable
data class StateCanRecord(
    val collectedAtEpochMs: Long? = null,
    val photos: List<String> = emptyList(),
    val lastModifiedEpochMs: Long = Instant.now().toEpochMilli(),
) {
    val isCollected: Boolean get() = collectedAtEpochMs != null
    val isVerified: Boolean get() = photos.isNotEmpty()
}
