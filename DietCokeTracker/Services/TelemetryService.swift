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

    /// Someone tapped a locked Pro preview.
    static func proGateTapped(_ feature: String) {
        signal("Pro.gateTapped", parameters: ["feature": feature])
    }

    static func drinkLogged(entry: DrinkEntry, hasPhoto: Bool, visibility: PostVisibility, totalDrinks: Int) {
        signal("Drink.logged", parameters: [
            "drinkType": entry.type.rawValue,
            "brand": entry.brand.rawValue,
            "hasPhoto": String(hasPhoto),
            "hasNote": String(entry.note?.isEmpty == false),
            "rating": entry.rating.map { String($0.rawValue) } ?? "none",
            "visibility": visibility.rawValue,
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
