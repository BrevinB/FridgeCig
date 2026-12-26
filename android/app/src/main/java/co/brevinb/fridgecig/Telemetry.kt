package co.brevinb.fridgecig

import android.os.Handler
import android.os.Looper
import android.util.Log
import co.brevinb.fridgecig.model.Badge
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.social.LeaderboardPeriod
import co.brevinb.fridgecig.social.LeaderboardScope
import com.telemetrydeck.sdk.TelemetryDeck

/**
 * Anonymous usage events, sent to the same TelemetryDeck app as iPhone. Names, parameters
 * and values match iOS `TelemetryService`, so charts cover both; split them by
 * `TelemetryDeck.Device.platform`. Debug builds send test signals, which stay out of real charts.
 *
 * Never send names, notes, photos, places, friend codes or anything else a person typed.
 */
object Telemetry {
    private const val APP_ID = "85FCB33C-FEAD-41C8-9091-6DB9C9C414BA"
    private const val NAMESPACE = "com.blalockcreativeco"

    private val main by lazy { Handler(Looper.getMainLooper()) }
    private var started = false

    /**
     * Starts the SDK with the first signal, not in `Application.onCreate`: Android also launches
     * the process for widget refreshes and reminders, and starting there would count each one as
     * a session. Everything runs on the main thread because the SDK observes the app's lifecycle.
     */
    private fun signal(name: String, vararg params: Pair<String, String>) {
        main.post {
            // Analytics must never be the reason the app crashes.
            runCatching {
                if (!started) {
                    TelemetryDeck.start(
                        FridgeCigApp.instance,
                        TelemetryDeck.Builder().appID(APP_ID).namespace(NAMESPACE).testMode(BuildConfig.DEBUG),
                    )
                    started = true
                }
                TelemetryDeck.signal(name, params = params.toMap())
            }.onFailure { Log.w("Telemetry", "Couldn't send $name", it) }
        }
    }

    // App

    fun appOpened(launchCount: Long, hasCompletedOnboarding: Boolean) =
        signal("App.opened", "launchCount" to "$launchCount", "hasCompletedOnboarding" to "$hasCompletedOnboarding")

    fun tabSelected(tab: String) = signal("Tab.selected", "tab" to tab)

    // Onboarding

    fun onboardingStarted() = signal("Onboarding.started")
    fun onboardingPageViewed(page: Int) = signal("Onboarding.pageViewed", "page" to "$page")

    /** `drinkType` is null when someone skips picking their usual (iPhone has no skip). */
    fun onboardingCompleted(brand: BeverageBrand, drinkType: DrinkType?, loggedFirstDrink: Boolean) = signal(
        "Onboarding.completed",
        "brand" to brand.raw, "drinkType" to (drinkType?.raw ?: "none"), "loggedFirstDrink" to "$loggedFirstDrink",
    )

    // Drinks

    fun addDrinkOpened() = signal("AddDrink.opened")

    /** `source` (Android only): "app" or "widget". */
    fun drinkLogged(entry: DrinkEntry, visibility: String, totalDrinks: Int, source: String) = signal(
        "Drink.logged",
        "drinkType" to entry.type.raw,
        "brand" to entry.brand.raw,
        "hasPhoto" to "${entry.photoFilename != null}",
        "hasNote" to "${!entry.note.isNullOrEmpty()}",
        "rating" to (entry.rating?.value?.toString() ?: "none"),
        "visibility" to visibility,
        "hasPrice" to "${entry.price != null}",
        "hasPlace" to "${!entry.placeName.isNullOrEmpty()}",
        "isSpecialEdition" to "${entry.specialEdition != null}",
        "totalDrinks" to "$totalDrinks",
        "isFirstDrink" to "${totalDrinks == 1}",
        "source" to source,
    )

    fun drinkDeleted() = signal("Drink.deleted")
    fun badgeUnlocked(badge: Badge) =
        signal("Badge.unlocked", "badgeID" to badge.id, "rarity" to badge.rarity.name.lowercase())
    fun streakReached(days: Int) = signal("Streak.reached", "days" to "$days")

    // Pro

    private var pendingHighlight: String? = null

    /** Someone tapped a locked Pro feature (iOS `ProFeature` raw value). The paywall it opens is credited to it. */
    fun proGateTapped(feature: String) {
        pendingHighlight = feature
        signal("Pro.gateTapped", "feature" to feature)
    }

    /** The feature that opened this paywall, or "none". Reading it clears it. */
    fun takeHighlight(): String = (pendingHighlight ?: "none").also { pendingHighlight = null }

    fun paywallViewed(highlight: String) = signal("Paywall.viewed", "highlight" to highlight)
    fun purchaseStarted(plan: String, productID: String, highlight: String) =
        signal("Purchase.started", "plan" to plan, "productID" to productID, "highlight" to highlight)

    /** `result`: completed, cancelled, failed, or pending (completed but Pro not active yet). */
    fun purchaseFinished(result: String, plan: String, productID: String, highlight: String, reason: String? = null) = signal(
        "Purchase.finished",
        *listOfNotNull("result" to result, "plan" to plan, "productID" to productID, "highlight" to highlight,
            reason?.let { "reason" to it.take(80) }).toTypedArray(),
    )

    fun restoreFinished(result: String, highlight: String) =
        signal("Purchase.restored", "result" to result, "highlight" to highlight)

    // Social

    fun socialSectionViewed(section: String) = signal("Social.sectionViewed", "section" to section)
    fun profileCreated() = signal("Social.profileCreated")
    fun friendRequestSent() = signal("Friend.requestSent")
    fun friendRequestAccepted() = signal("Friend.requestAccepted")
    fun inviteShared(source: String) = signal("Invite.shared", "source" to source)
    fun reactionSent(reaction: String, isGlobal: Boolean) =
        signal("Reaction.sent", "reaction" to reaction, "isGlobal" to "$isGlobal")
    fun inboxOpened(unread: Int) = signal("Inbox.opened", "unread" to "$unread")
    fun globalFeedOpened() = signal("GlobalFeed.opened", "source" to "social")

    /** Position 0 is the newest photo. */
    fun globalPhotoOpened(position: Int) =
        signal("GlobalFeed.photoOpened", "source" to "social", "position" to "$position")

    fun leaderboardViewed(scope: LeaderboardScope, period: LeaderboardPeriod) =
        signal("Leaderboard.viewed", "scope" to scope.label, "category" to category(period))

    /** iOS `LeaderboardCategory` raw values. */
    internal fun category(period: LeaderboardPeriod): String = when (period) {
        LeaderboardPeriod.STREAK -> "Streak"
        LeaderboardPeriod.WEEKLY -> "Weekly DCs"
        LeaderboardPeriod.WEEKLY_OUNCES -> "Weekly oz"
        LeaderboardPeriod.MONTHLY -> "Monthly DCs"
        LeaderboardPeriod.MONTHLY_OUNCES -> "Monthly oz"
        LeaderboardPeriod.ALL_TIME -> "All-Time DCs"
        LeaderboardPeriod.ALL_TIME_OUNCES -> "All-Time oz"
    }

    // Restaurant Guide and notifications

    fun guideOpened() = signal("Guide.opened", "source" to "more")
    fun restaurantReported(pour: String, source: String) = signal("Guide.reported", "pour" to pour, "source" to source)
    fun notificationPermissionResult(granted: Boolean) =
        signal("Notifications.permissionResult", "granted" to "$granted", "source" to "settings")
}
