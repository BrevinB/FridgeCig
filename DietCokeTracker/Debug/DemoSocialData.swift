//
//  DemoSocialData.swift
//  FridgeCig
//
//  Social screens for marketing captures (DEBUG simulator builds, with -screenshotDemo YES).
//  Nothing is read from or written to CloudKit or Supabase: the people are made up, and
//  the photos are our own, read straight from a folder on the Mac:
//
//      -demoFeed /path/to/screenshots/marketing/demo-feed    (feed.json + the photos)
//      -tab social -feedScope Global                         the Global feed
//      -tab social -socialSection Leaderboard | Friends
//

#if DEBUG && targetEnvironment(simulator)
import UIKit

enum DemoSocialData {
    static let photoPrefix = "demo:"

    static var isActive: Bool { UserDefaults.standard.bool(forKey: "screenshotDemo") }

    private static var folder: URL? {
        UserDefaults.standard.string(forKey: "demoFeed").map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    private struct Post: Decodable {
        let photo: String
        let name: String
        let emoji: String?
        let drink: DrinkType
        let ounces: Double?
        let edition: SpecialEdition?
        let rating: DrinkRating?
        let note: String?
        let minutesAgo: Double
        let pro: Bool?
        let reactions: [String: Int]?
    }

    /// The Global feed, newest first. Empty without -demoFeed.
    static func globalFeed() -> [ActivityItem] {
        guard let folder else { return [] }
        do {
            let data = try Data(contentsOf: folder.appendingPathComponent("feed.json"))
            return try JSONDecoder().decode([Post].self, from: data).map(item).sorted { $0.timestamp > $1.timestamp }
        } catch {
            print("FC-RIG: demo feed failed to load: \(error)")
            return []
        }
    }

    static func photo(_ reference: String) -> UIImage? {
        guard let folder else { return nil }
        let name = String(reference.dropFirst(photoPrefix.count))
        return UIImage(contentsOfFile: folder.appendingPathComponent(name).path)
    }

    private static func item(_ post: Post) -> ActivityItem {
        var userIDs: [String] = []
        var entries: [String] = []
        for (reaction, count) in post.reactions ?? [:] {
            for n in 0..<count {
                let id = "demo-\(reaction)-\(n)"
                userIDs.append(id)
                if reaction != Reaction.cheers.rawValue { entries.append("\(id)|\(reaction)") }
            }
        }
        return ActivityItem(
            userID: "demo-\(post.name)",
            displayName: post.name,
            type: .drinkLog,
            timestamp: Date().addingTimeInterval(-post.minutesAgo * 60),
            payload: .forDrink(type: post.drink, note: post.note, hasPhoto: true,
                               photoURL: photoPrefix + post.photo, rating: post.rating,
                               ounces: post.ounces, specialEdition: post.edition),
            cheersCount: userIDs.count,
            cheersUserIDs: userIDs,
            reactionEntries: entries,
            isPremium: post.pro ?? false,
            isGlobalPhoto: true,
            visibility: .public,
            profileEmoji: post.emoji
        )
    }

    /// The signed-in person on the Social tab; stats match ScreenshotDataManager's history.
    static func identity() -> (UserIdentity, UserProfile) {
        let identity = UserIdentity(displayName: "FizzyLegend", friendCode: "DCLOVER1", username: "fizzylegend")
        var profile = UserProfile(from: identity)
        profile.profileEmoji = "🥤"
        profile.currentStreak = 14
        profile.weeklyDrinks = 17
        profile.weeklyOunces = 301
        profile.monthlyDrinks = 52
        profile.monthlyOunces = 880
        profile.allTimeDrinks = 69
        profile.allTimeOunces = 1127
        return (identity, profile)
    }
}
#endif
