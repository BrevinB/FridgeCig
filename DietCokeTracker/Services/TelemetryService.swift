import Foundation
import TelemetryDeck

/// Thin wrapper around the TelemetryDeck SDK.
///
/// TelemetryDeck is privacy-preserving (anonymized user identifiers, no device
/// fingerprinting), so no ATT prompt is required. Signals sent from DEBUG builds
/// are automatically marked as test signals and filtered out of production charts.
enum TelemetryService {
    /// Call once, as early as possible in the app's lifecycle.
    static func initialize() {
        let config = TelemetryDeck.Config(appID: "85FCB33C-FEAD-41C8-9091-6DB9C9C414BA")
        TelemetryDeck.initialize(config: config)
    }

    /// Send a signal with optional parameters.
    static func signal(_ name: String, parameters: [String: String] = [:]) {
        TelemetryDeck.signal(name, parameters: parameters)
    }

    // MARK: - App events

    static func appOpened(launchCount: Int, hasCompletedOnboarding: Bool) {
        signal("App.opened", parameters: [
            "launchCount": String(launchCount),
            "hasCompletedOnboarding": String(hasCompletedOnboarding)
        ])
    }

    static func onboardingStarted() {
        signal("Onboarding.started")
    }

    static func onboardingPageViewed(page: Int) {
        signal("Onboarding.pageViewed", parameters: ["page": String(page)])
    }

    static func onboardingCompleted(brand: BeverageBrand, drinkType: DrinkType, loggedFirstDrink: Bool) {
        signal("Onboarding.completed", parameters: [
            "brand": brand.rawValue,
            "drinkType": drinkType.rawValue,
            "loggedFirstDrink": String(loggedFirstDrink)
        ])
    }

    static func onboardingProfileCreated(editedName: Bool, hasEmoji: Bool) {
        signal("Onboarding.profileCreated", parameters: [
            "editedName": String(editedName),
            "hasEmoji": String(hasEmoji)
        ])
    }

    static func leaderboardPromptShown(source: String) {
        signal("Leaderboard.promptShown", parameters: ["source": source])
    }

    static func leaderboardPromptJoined(source: String, editedName: Bool) {
        signal("Leaderboard.promptJoined", parameters: [
            "source": source,
            "editedName": String(editedName)
        ])
    }

    static func addDrinkOpened() {
        signal("AddDrink.opened")
    }

    static func paywallViewed(highlight: String? = nil) {
        signal("Paywall.viewed", parameters: ["highlight": highlight ?? "none"])
    }

    // MARK: - Purchases

    /// `highlight` is the Pro feature that opened the paywall ("none" from Settings and similar).
    static func purchaseStarted(plan: String, productID: String, highlight: String?) {
        signal("Purchase.started", parameters: ["plan": plan, "productID": productID, "highlight": highlight ?? "none"])
    }

    /// `result`: completed, cancelled, failed, or pending (completed but Pro not active yet).
    static func purchaseFinished(result: String, plan: String, productID: String, highlight: String?, reason: String? = nil) {
        var p = ["result": result, "plan": plan, "productID": productID, "highlight": highlight ?? "none"]
        if let reason { p["reason"] = String(reason.prefix(80)) }
        signal("Purchase.finished", parameters: p)
    }

    static func restoreFinished(result: String, highlight: String?) {
        signal("Purchase.restored", parameters: ["result": result, "highlight": highlight ?? "none"])
    }

    // MARK: - Word of mouth

    /// Someone opened the share sheet for their friend invite. `source`: where from.
    static func inviteShared(source: String) {
        signal("Invite.shared", parameters: ["source": source])
    }

    static func reactionSent(_ reaction: String, isGlobal: Bool) {
        signal("Reaction.sent", parameters: ["reaction": reaction, "isGlobal": String(isGlobal)])
    }

    static func inboxOpened(unread: Int) {
        signal("Inbox.opened", parameters: ["unread": String(unread)])
    }

    // MARK: - Restaurant Guide

    static func guideOpened(source: String) {
        signal("Guide.opened", parameters: ["source": source])
    }

    /// The Today card offering to turn on location: "tapped" or "dismissed".
    static func guideInvite(_ action: String) {
        signal("Guide.todayInvite", parameters: ["action": action])
    }

    /// Someone tapped a locked Pro preview.
    static func proGateTapped(_ feature: String) {
        signal("Pro.gateTapped", parameters: ["feature": feature])
    }

    static func restaurantReported(pour: String, source: String) {
        signal("Guide.reported", parameters: ["pour": pour, "source": source])
    }

    static func drinkLogged(entry: DrinkEntry, hasPhoto: Bool, visibility: PostVisibility, totalDrinks: Int) {
        signal("Drink.logged", parameters: [
            "drinkType": entry.type.rawValue,
            "brand": entry.brand.rawValue,
            "hasPhoto": String(hasPhoto),
            "hasNote": String(entry.note?.isEmpty == false),
            "rating": entry.rating.map { String($0.rawValue) } ?? "none",
            "visibility": visibility.rawValue,
            "hasPrice": String(entry.price != nil),
            "hasPlace": String(entry.placeName?.isEmpty == false),
            "isSpecialEdition": String(entry.specialEdition != nil),
            "totalDrinks": String(totalDrinks),
            "isFirstDrink": String(totalDrinks == 1)
        ])
    }

    static func notificationPromptShown(source: String) {
        signal("Notifications.promptShown", parameters: ["source": source])
    }

    static func notificationPermissionResult(granted: Bool, source: String) {
        signal("Notifications.permissionResult", parameters: [
            "granted": String(granted),
            "source": source
        ])
    }

    static func drinkDeleted() {
        signal("Drink.deleted")
    }

    // MARK: - Wrapped

    static func wrappedOpened(year: Int, source: String) {
        signal("Wrapped.opened", parameters: ["year": String(year), "source": source])
    }

    static func wrappedCompleted(year: Int, slideCount: Int) {
        signal("Wrapped.completed", parameters: ["year": String(year), "slideCount": String(slideCount)])
    }

    static func wrappedImportOpened(year: Int, source: String) {
        signal("Wrapped.importOpened", parameters: ["year": String(year), "source": source])
    }

    static func wrappedImportSaved(year: Int, drinks: Int, months: Int) {
        signal("Wrapped.importSaved", parameters: [
            "year": String(year),
            "drinks": String(drinks),
            "months": String(months)
        ])
    }

    static func wrappedImportFinished(year: Int, drinks: Int) {
        signal("Wrapped.importFinished", parameters: ["year": String(year), "drinks": String(drinks)])
    }

    static func wrappedShared(year: Int) {
        signal("Wrapped.shared", parameters: ["year": String(year)])
    }

    static func badgeUnlocked(_ badge: Badge) {
        signal("Badge.unlocked", parameters: [
            "badgeID": badge.id,
            "rarity": badge.rarity.rawValue
        ])
    }

    static func streakReached(days: Int) {
        signal("Streak.reached", parameters: ["days": String(days)])
    }

    // MARK: - Navigation

    static func tabSelected(_ tab: String) {
        signal("Tab.selected", parameters: ["tab": tab])
    }

    static func socialSectionViewed(_ section: String) {
        signal("Social.sectionViewed", parameters: ["section": section])
    }

    /// `source`: "today" (See All on the Today tab) or "social".
    static func globalFeedOpened(source: String) {
        signal("GlobalFeed.opened", parameters: ["source": source])
    }

    /// `source`: "today" (straight from the Today tab), "todaySeeAll" or "social". Position 0 is the newest.
    static func globalPhotoOpened(source: String, position: Int) {
        signal("GlobalFeed.photoOpened", parameters: ["source": source, "position": String(position)])
    }

    static func leaderboardViewed(scope: LeaderboardScope, category: LeaderboardCategory) {
        signal("Leaderboard.viewed", parameters: [
            "scope": scope.rawValue,
            "category": category.rawValue
        ])
    }

    // MARK: - Social

    static func profileCreated() {
        signal("Social.profileCreated")
    }

    static func friendRequestSent() {
        signal("Friend.requestSent")
    }

    static func friendRequestAccepted() {
        signal("Friend.requestAccepted")
    }
}
