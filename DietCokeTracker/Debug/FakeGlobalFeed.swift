//
//  FakeGlobalFeed.swift
//  FridgeCig
//
//  Made-up Global feed posts for Settings → Debug → "Populate Fake Global Feed".
//  Works on real devices too, so the pictures are drawn here instead of read from files.
//  Everything stays in memory: nothing about these posts is sent to CloudKit or Supabase.
//

#if DEBUG
import UIKit

enum FakeGlobalFeed {
    static let photoPrefix = "fakeglobal:"
    private static let userPrefix = "fakeglobal-user-"

    /// Reactions, reports and blocks on these people must never leave the device.
    static func isFake(userID: String) -> Bool { userID.hasPrefix(userPrefix) }

    static func items() -> [ActivityItem] {
        let posts: [(name: String, emoji: String, drink: DrinkType, rating: DrinkRating?, note: String?, minutesAgo: Double, reactions: [Reaction: Int])] = [
            ("fizzfan", "🥤", .bottle20oz, .transcendent, "first sip of the day", 4, [.love: 9, .fire: 6, .cheers: 3]),
            ("CanDoAttitude", "😎", .regularCan, .crisp, nil, 18, [.fire: 12]),
            ("A Really Long Display Name Here", "🦄", .mcdonaldsLarge, .transcendent, "McDonald's just hits different, and this note is long enough to wrap onto a few lines", 41, [.same: 5, .lol: 2]),
            ("minimalist", "🐭", .miniCan, .decent, nil, 65, [:]),
            ("tallboy", "🦒", .tallCan, .crisp, "tall can, tall day", 130, [.cheers: 1]),
            ("FountainQueen", "👑", .fountainLarge, .transcendent, "pebble ice!!", 200, [.love: 31, .fire: 14]),
            ("flatearther", "🌎", .bottle20oz, .flat, "left it open overnight", 320, [.lol: 22]),
            ("deskfridge", "💻", .regularCan, nil, nil, 480, [.same: 3]),
            ("roadtrip", "🚗", .mcdonaldsLarge, .meh, "too much ice", 900, [:]),
            ("fizzfan", "🥤", .miniCan, .crisp, nil, 1500, [.cheers: 4]),
            ("NightOwl", "🦉", .regularCan, .decent, "2am can", 2100, [.fire: 2, .same: 7]),
            ("poolside", "🏖️", .tallCan, .transcendent, nil, 4400, [.love: 8]),
        ]
        return posts.enumerated().map { index, post in
            var userIDs: [String] = []
            var entries: [String] = []
            for (reaction, count) in post.reactions {
                for n in 0..<count {
                    let id = "\(userPrefix)\(reaction.rawValue)-\(n)"
                    userIDs.append(id)
                    if reaction != .cheers { entries.append("\(id)|\(reaction.rawValue)") }
                }
            }
            // One confession, so the Regular Coke jokes are easy to check.
            let brand: BeverageBrand = index == 1 ? .regularCoke : .dietCoke
            return ActivityItem(
                userID: userPrefix + post.name,
                displayName: post.name,
                type: .drinkLog,
                timestamp: Date().addingTimeInterval(-post.minutesAgo * 60),
                payload: .forDrink(type: post.drink, note: post.note, hasPhoto: true,
                                   photoURL: "\(photoPrefix)\(index)", rating: post.rating,
                                   ounces: post.drink.ounces, brand: brand),
                cheersCount: userIDs.count,
                cheersUserIDs: userIDs,
                reactionEntries: entries,
                isPremium: index % 4 == 0,
                isGlobalPhoto: true,
                visibility: .public,
                profileEmoji: post.emoji
            )
        }
    }

    /// A colored gradient with a cup on it. Mixes portrait, square and landscape, like real photos.
    static func photo(_ reference: String) -> UIImage? {
        guard let index = Int(reference.dropFirst(photoPrefix.count)) else { return nil }
        let sizes = [CGSize(width: 900, height: 1200), CGSize(width: 1000, height: 1000), CGSize(width: 1200, height: 900)]
        let size = sizes[index % sizes.count]
        let hue = CGFloat((index * 5) % 12) / 12
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let colors = [UIColor(hue: hue, saturation: 0.45, brightness: 0.95, alpha: 1).cgColor,
                          UIColor(hue: hue, saturation: 0.8, brightness: 0.5, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: .zero,
                                                     end: CGPoint(x: size.width, y: size.height), options: [])
            }
            let cup = NSAttributedString(string: "🥤", attributes: [.font: UIFont.systemFont(ofSize: 420)])
            let cupSize = cup.size()
            cup.draw(at: CGPoint(x: (size.width - cupSize.width) / 2, y: (size.height - cupSize.height) / 2))
        }
    }
}
#endif
