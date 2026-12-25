package co.brevinb.fridgecig.logic

/**
 * Copy for the Regular Coke "shame" feature, matching iOS. Teases brand disloyalty
 * only: never sugar, calories or anyone's body.
 */
object RegularCokeShame {
    /** Follows "Regular Coke" on the row under the brands. */
    const val PICKER_TEASER = "we need to talk"
    const val PICKER_LINE = "Regular Coke. We won't tell anyone. It won't count."
    const val DOESNT_COUNT = "Doesn't count toward your streak, stats or the leaderboard."

    // Posting it to Global is allowed. It's a confession.
    const val CONFESS_TOGGLE = "Confess to Global"
    const val CONFESS_CAPTION = "🚨 Everyone will see this. Everyone."
    const val PRIVATE_CAPTION = "🤫 Just between you and the fridge."
    const val CONFESSED_LINE = "It's off your chest and headed for the Global feed. Good luck."
    const val FEED_BADGE = "🚨 STRAYED"
    /** Payload key on a Regular Coke post, sent instead of the brand (older iPhone apps can't read that brand). */
    const val PAYLOAD_KEY = "strayed"

    val verdicts = listOf(
        "Posted willingly. Brave.",
        "The whole fridge has seen this.",
        "This could have stayed private.",
        "Confession accepted. Forgiveness pending.",
        "Somewhere, a silver can just fell over.",
        "We're all going to act normal about this.",
    )

    /** The line under a confession, picked from the post's ID so iPhone and Android show the same one. */
    fun verdict(postId: String): String =
        verdicts[postId.sumOf { c -> Character.digit(c, 16).coerceAtLeast(0) } % verdicts.size]

    private val roasts = listOf(
        "The fridge saw that.",
        "Diet Coke is choosing to believe this was a mistake.",
        "Logged. Your can collection has been notified.",
        "We'll pretend this never happened. Your stats already are.",
        "Bold move. Wrong can.",
        "Somewhere, a silver can sheds a single tear.",
        "This one's off the record. Like it never happened.",
        "Your streak didn't see a thing. We covered for you.",
        "A moment of weakness has been recorded.",
        "Respectfully: who hurt you?",
    )

    /** A roast for the nth time someone strays (1-based), escalating a little on repeats. */
    fun roast(strayNumber: Int): String = when {
        strayNumber <= 1 -> "First time? It happens. Once."
        strayNumber == 10 -> "Ten Regular Cokes. The fridge has called a meeting."
        strayNumber == 25 -> "Twenty-five. At this point it's a second family."
        else -> roasts[(strayNumber * 7) % roasts.size]
    }
}
