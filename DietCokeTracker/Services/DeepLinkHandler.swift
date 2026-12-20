import Foundation
import SwiftUI

/// Handles deep link navigation for the app
@MainActor
class DeepLinkHandler: ObservableObject {
    static let shared = DeepLinkHandler()

    // URL scheme: fridgecig://
    static let urlScheme = "fridgecig"

    // Deep link paths
    enum DeepLinkPath: String {
        case friend = "friend"      // fridgecig://friend/CODE
        case addDrink = "add"       // fridgecig://add
        case stats = "stats"        // fridgecig://stats
        case badges = "badges"      // fridgecig://badges
        case states = "states"      // fridgecig://states
        case paywall = "paywall"    // fridgecig://paywall
        case wrapped = "wrapped"    // fridgecig://wrapped[/YEAR]
    }

    // Published state for navigation
    @Published var pendingFriendCode: String?
    @Published var shouldNavigateToAddFriend = false
    @Published var shouldNavigateToAddDrink = false
    @Published var shouldNavigateToStats = false
    @Published var shouldNavigateToBadges = false
    @Published var shouldNavigateToStateCans = false
    @Published var shouldShowPaywall = false
    @Published var shouldShowTodayRecap = false
    @Published var shouldNavigateToGlobalFeed = false
    /// Opens Social's notifications (from a cheers/reaction push).
    @Published var shouldShowInbox = false
    /// Year of Wrapped to open from a deep link.
    @Published var pendingWrappedYear: Int?

    private init() {}

    /// Generate a shareable deep link URL for a friend code
    static func friendCodeURL(code: String) -> URL {
        URL(string: "\(urlScheme)://\(DeepLinkPath.friend.rawValue)/\(code)")!
    }

    /// A web link that works for everyone: people without the app land on a page with the
    /// code and App Store / Android beta buttons; people with it can open the app from there.
    /// (fridgecig:// links do nothing for someone who hasn't installed it yet.)
    static func inviteURL(code: String, displayName: String? = nil) -> URL {
        var c = URLComponents(string: "https://brevinb.github.io/FridgeCig-Legal/add/")!
        var items = [URLQueryItem(name: "c", value: code)]
        if let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            items.append(URLQueryItem(name: "n", value: String(name.prefix(40))))
        }
        c.queryItems = items
        return c.url!
    }

    /// The text that goes with an invite. The code is in the text too, so it survives
    /// apps that strip links.
    static func friendShareText(code: String, displayName: String?) -> String {
        "Add me on FridgeCig 🥤 My friend code is \(code)\n\(inviteURL(code: code, displayName: displayName).absoluteString)"
    }

    /// Handle an incoming URL
    func handleURL(_ url: URL) -> Bool {
        guard url.scheme == Self.urlScheme else {
            return false
        }

        let host = url.host
        let pathComponents = url.pathComponents.filter { $0 != "/" }

        switch host {
        case DeepLinkPath.friend.rawValue:
            // fridgecig://friend/CODE
            if let code = pathComponents.first, code.count == 8 {
                pendingFriendCode = code.uppercased()
                shouldNavigateToAddFriend = true
                return true
            }
        case DeepLinkPath.addDrink.rawValue:
            // fridgecig://add
            shouldNavigateToAddDrink = true
            return true
        case DeepLinkPath.stats.rawValue:
            // fridgecig://stats
            shouldNavigateToStats = true
            return true
        case DeepLinkPath.badges.rawValue:
            // fridgecig://badges
            shouldNavigateToBadges = true
            return true
        case DeepLinkPath.states.rawValue:
            // fridgecig://states
            shouldNavigateToStateCans = true
            return true
        case DeepLinkPath.paywall.rawValue:
            // fridgecig://paywall
            shouldShowPaywall = true
            return true
        case DeepLinkPath.wrapped.rawValue:
            // fridgecig://wrapped or fridgecig://wrapped/2026
            if let year = pathComponents.first.flatMap(Int.init) ?? WrappedAvailability.year() {
                pendingWrappedYear = year
                return true
            }
        default:
            break
        }

        return false
    }

    /// Programmatic navigation to the Global feed (Social tab → Feed → Global)
    func navigateToGlobalFeed() {
        shouldNavigateToGlobalFeed = true
    }

    /// Clear navigation state after handling
    func clearPendingNavigation() {
        pendingFriendCode = nil
        shouldNavigateToAddFriend = false
        shouldNavigateToAddDrink = false
        shouldNavigateToStats = false
        shouldNavigateToBadges = false
        shouldNavigateToStateCans = false
        shouldShowPaywall = false
        shouldShowTodayRecap = false
        shouldNavigateToGlobalFeed = false
        pendingWrappedYear = nil
    }

    /// Clear just the friend code state
    func clearPendingFriendCode() {
        pendingFriendCode = nil
        shouldNavigateToAddFriend = false
    }
}

// MARK: - View Extension for Deep Link Handling

extension View {
    func handleDeepLinks() -> some View {
        self.onOpenURL { url in
            _ = DeepLinkHandler.shared.handleURL(url)
        }
    }
}
