import Foundation
import SwiftUI
import CloudKit

// MARK: - Activity Type

enum ActivityType: String, Codable {
    case badgeUnlock       // User unlocked a badge
    case streakMilestone   // User hit a streak milestone (7, 30, 100+ days)
    case drinkLog          // User logged a drink (opt-in, with photo)

    var icon: String {
        switch self {
        case .badgeUnlock: return "trophy.fill"
        case .streakMilestone: return "flame.fill"
        case .drinkLog: return "can"
        }
    }

    var usesCustomIcon: Bool {
        switch self {
        case .badgeUnlock, .streakMilestone: return false
        case .drinkLog: return true
        }
    }

    var color: Color {
        switch self {
        case .badgeUnlock: return .yellow
        case .streakMilestone: return .orange
        case .drinkLog: return .dietCokeRed
        }
    }
}

// MARK: - Activity Item

struct ActivityItem: Identifiable, Codable {
    let id: UUID
    let userID: String
    let displayName: String
    let type: ActivityType
    let timestamp: Date
    let payload: ActivityPayload
    var cheersCount: Int
    var cheersUserIDs: [String]
    /// "userID|reaction" for anyone who reacted with something other than 🎉. Older app
    /// versions only know `cheersUserIDs`, so that stays the list of who reacted; an entry
    /// here only counts while its user is still in `cheersUserIDs`. Since 2.6.1 each reaction
    /// also adds "userID|at:<unix seconds>" (older versions skip entries they can't read).
    var reactionEntries: [String]?
    /// When CloudKit last saved this post: no reaction on it can be newer.
    var modifiedAt: Date?
    var isPremium: Bool
    var isGlobalPhoto: Bool
    var visibility: PostVisibility
    var profilePhotoID: String?
    var profileEmoji: String?

    /// A Regular Coke, confessed.
    var isStray: Bool { payload.strayed == true }

    var isLocalOnly: Bool {
        visibility == .onlyMe
    }

    init(
        id: UUID = UUID(),
        userID: String,
        displayName: String,
        type: ActivityType,
        timestamp: Date = Date(),
        payload: ActivityPayload,
        cheersCount: Int = 0,
        cheersUserIDs: [String] = [],
        reactionEntries: [String]? = nil,
        isPremium: Bool = false,
        isGlobalPhoto: Bool = false,
        visibility: PostVisibility = .friends,
        profilePhotoID: String? = nil,
        profileEmoji: String? = nil
    ) {
        self.id = id
        self.userID = userID
        self.displayName = displayName
        self.type = type
        self.timestamp = timestamp
        self.payload = payload
        self.cheersCount = cheersCount
        self.cheersUserIDs = cheersUserIDs
        self.reactionEntries = reactionEntries
        self.isPremium = isPremium
        self.isGlobalPhoto = isGlobalPhoto
        self.visibility = visibility
        self.profilePhotoID = profilePhotoID
        self.profileEmoji = profileEmoji
    }

    var formattedTime: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: timestamp, relativeTo: Date())
    }

    var title: String {
        switch type {
        case .badgeUnlock:
            return "\(displayName) earned a badge"
        case .streakMilestone:
            if let streakDays = payload.streakDays {
                return "\(displayName) hit a \(streakDays)-day streak"
            }
            return "\(displayName) is on a streak"
        case .drinkLog:
            return isStray ? "\(displayName) strayed" : "\(displayName) logged a drink"
        }
    }

    var subtitle: String? {
        switch type {
        case .badgeUnlock:
            return payload.badgeTitle
        case .streakMilestone:
            return payload.streakMessage
        case .drinkLog:
            return payload.drinkType?.displayName
        }
    }
}

// MARK: - Activity Payload

struct ActivityPayload: Codable {
    // Badge info
    var badgeID: String?
    var badgeTitle: String?
    var badgeIcon: String?
    var badgeRarity: BadgeRarity?

    // Streak info
    var streakDays: Int?
    var streakMessage: String?

    // Drink log info
    var drinkType: DrinkType?
    var drinkNote: String?
    var hasPhoto: Bool?
    var photoURL: String?  // CloudKit asset URL for shared photos
    var drinkEntryID: String?  // Links activity to drink entry for deletion
    var drinkRating: DrinkRating?
    var drinkOunces: Double?
    var drinkSpecialEdition: String?  // SpecialEdition raw value
    var drinkBrand: BeverageBrand?
    var drinkStateCode: String?  // 2-letter code for America 250 mini cans
    /// A Regular Coke. Sent instead of `drinkBrand`: apps before 2.6.1 don't know that
    /// brand and would fail to read the whole payload, photo included.
    var strayed: Bool?

    init(
        badgeID: String? = nil,
        badgeTitle: String? = nil,
        badgeIcon: String? = nil,
        badgeRarity: BadgeRarity? = nil,
        streakDays: Int? = nil,
        streakMessage: String? = nil,
        drinkType: DrinkType? = nil,
        drinkNote: String? = nil,
        hasPhoto: Bool? = nil,
        photoURL: String? = nil,
        drinkEntryID: String? = nil,
        drinkRating: DrinkRating? = nil,
        drinkOunces: Double? = nil,
        drinkSpecialEdition: String? = nil,
        drinkBrand: BeverageBrand? = nil,
        drinkStateCode: String? = nil
    ) {
        self.badgeID = badgeID
        self.badgeTitle = badgeTitle
        self.badgeIcon = badgeIcon
        self.badgeRarity = badgeRarity
        self.streakDays = streakDays
        self.streakMessage = streakMessage
        self.drinkType = drinkType
        self.drinkNote = drinkNote
        self.hasPhoto = hasPhoto
        self.photoURL = photoURL
        self.drinkEntryID = drinkEntryID
        self.drinkRating = drinkRating
        self.drinkOunces = drinkOunces
        self.drinkSpecialEdition = drinkSpecialEdition
        self.drinkBrand = drinkBrand
        self.drinkStateCode = drinkStateCode
    }

    // MARK: - Factory Methods

    static func forBadge(_ badge: Badge) -> ActivityPayload {
        ActivityPayload(
            badgeID: badge.id,
            badgeTitle: badge.title,
            badgeIcon: badge.icon,
            badgeRarity: badge.rarity
        )
    }

    static func forStreak(_ days: Int) -> ActivityPayload {
        let message: String
        switch days {
        case 7: message = "One week strong!"
        case 30: message = "A whole month!"
        case 100: message = "Century club!"
        case 365: message = "A full year!"
        default: message = "Keep it going!"
        }

        return ActivityPayload(
            streakDays: days,
            streakMessage: message
        )
    }

    static func forDrink(type: DrinkType, note: String?, hasPhoto: Bool, photoURL: String? = nil, entryID: String? = nil, rating: DrinkRating? = nil, ounces: Double? = nil, specialEdition: SpecialEdition? = nil, brand: BeverageBrand? = nil, stateCode: String? = nil) -> ActivityPayload {
        var payload = ActivityPayload(
            drinkType: type,
            drinkNote: note,
            hasPhoto: hasPhoto,
            photoURL: photoURL,
            drinkEntryID: entryID,
            drinkRating: rating,
            drinkOunces: ounces,
            drinkSpecialEdition: specialEdition?.rawValue,
            drinkBrand: brand == .regularCoke ? nil : brand,
            drinkStateCode: stateCode
        )
        if brand == .regularCoke { payload.strayed = true }
        return payload
    }
}

// MARK: - User Sharing Preferences

enum PostVisibility: String, CaseIterable, Identifiable, Codable {
    case onlyMe = "Only Me"
    case friends = "Friends"
    case `public` = "Public"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .onlyMe: return "lock.fill"
        case .friends: return "person.2.fill"
        case .public: return "globe"
        }
    }
}

struct UserSharingPreferences: Codable {
    var shareBadges: Bool
    var shareStreakMilestones: Bool
    var shareDrinkLogs: Bool
    var showPhotosInFeed: Bool
    /// Whether Global is offered when logging a photo. On by default — the
    /// per-post "Post to" choice is the consent; this is the off switch.
    var sharePhotosGlobally: Bool

    init(
        shareBadges: Bool = true,
        shareStreakMilestones: Bool = true,
        shareDrinkLogs: Bool = true,
        showPhotosInFeed: Bool = true,
        sharePhotosGlobally: Bool = true
    ) {
        self.shareBadges = shareBadges
        self.shareStreakMilestones = shareStreakMilestones
        self.shareDrinkLogs = shareDrinkLogs
        self.showPhotosInFeed = showPhotosInFeed
        self.sharePhotosGlobally = sharePhotosGlobally
    }

    static let `default` = UserSharingPreferences()

    // Custom decoding to handle missing sharePhotosGlobally from older saved data
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        shareBadges = try container.decode(Bool.self, forKey: .shareBadges)
        shareStreakMilestones = try container.decode(Bool.self, forKey: .shareStreakMilestones)
        shareDrinkLogs = try container.decode(Bool.self, forKey: .shareDrinkLogs)
        showPhotosInFeed = try container.decode(Bool.self, forKey: .showPhotosInFeed)
        sharePhotosGlobally = try container.decodeIfPresent(Bool.self, forKey: .sharePhotosGlobally) ?? true
    }
}

// MARK: - CloudKit Conversion

extension ActivityItem {
    static let recordType = "ActivityItem"

    init?(from record: CKRecord) {
        guard let activityIDString = record["activityID"] as? String,
              let activityID = UUID(uuidString: activityIDString),
              let userID = record["userID"] as? String,
              let displayName = record["displayName"] as? String,
              let typeRaw = record["type"] as? String,
              let type = ActivityType(rawValue: typeRaw),
              let timestamp = record["timestamp"] as? Date else {
            return nil
        }

        self.id = activityID
        self.userID = userID
        self.displayName = displayName
        self.type = type
        self.timestamp = timestamp
        self.cheersCount = (record["cheersCount"] as? Int64).map { Int($0) } ?? 0
        self.cheersUserIDs = record["cheersUserIDs"] as? [String] ?? []
        self.reactionEntries = record["reactions"] as? [String]
        self.modifiedAt = record.modificationDate
        self.isPremium = (record["isPremium"] as? Int64 ?? 0) == 1
        self.isGlobalPhoto = (record["isGlobalPhoto"] as? Int64 ?? 0) == 1
        self.visibility = PostVisibility(rawValue: record["visibility"] as? String ?? "") ?? .friends
        self.profilePhotoID = record["profilePhotoID"] as? String
        self.profileEmoji = record["profileEmoji"] as? String

        // Decode payload from JSON
        if let payloadJSON = record["payloadJSON"] as? String,
           let payloadData = payloadJSON.data(using: .utf8),
           let payload = try? JSONDecoder().decode(ActivityPayload.self, from: payloadData) {
            self.payload = payload
        } else {
            self.payload = ActivityPayload()
        }
    }

    func toCKRecord() -> CKRecord {
        let record = CKRecord(recordType: Self.recordType)
        populateRecord(record)
        return record
    }

    func toCKRecord(existingRecordID: CKRecord.ID) -> CKRecord {
        let record = CKRecord(recordType: Self.recordType, recordID: existingRecordID)
        populateRecord(record)
        return record
    }

    private func populateRecord(_ record: CKRecord) {
        record["activityID"] = id.uuidString
        record["userID"] = userID
        record["displayName"] = displayName
        record["type"] = type.rawValue
        record["timestamp"] = timestamp
        record["cheersCount"] = cheersCount
        // CloudKit can't initialize a new field with an empty array, so only set if non-empty
        if !cheersUserIDs.isEmpty {
            record["cheersUserIDs"] = cheersUserIDs
        }
        if let reactionEntries, !reactionEntries.isEmpty {
            record["reactions"] = reactionEntries
        }
        record["isPremium"] = isPremium ? 1 : 0
        record["isGlobalPhoto"] = isGlobalPhoto ? 1 : 0
        record["visibility"] = visibility.rawValue
        record["profilePhotoID"] = profilePhotoID
        record["profileEmoji"] = profileEmoji

        // Store entryID as a top-level queryable field for efficient deletion lookups
        if let entryID = payload.drinkEntryID {
            record["entryID"] = entryID
        }

        // Encode payload to JSON
        if let payloadData = try? JSONEncoder().encode(payload),
           let payloadJSON = String(data: payloadData, encoding: .utf8) {
            record["payloadJSON"] = payloadJSON
        }
    }
}

// MARK: - Reactions

/// The reactions anyone can leave on a post. `cheers` is the original 👏, and what older
/// app versions (and Android before 1.1) show for every reaction.
enum Reaction: String, CaseIterable, Identifiable, Codable {
    case cheers, fire, love, lol, same

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .cheers: return "👏"
        case .fire: return "🔥"
        case .love: return "😍"
        case .lol: return "😂"
        case .same: return "🥤"
        }
    }

    var label: String {
        switch self {
        case .cheers: return "Cheers"
        case .fire: return "Fire"
        case .love: return "Love it"
        case .lol: return "LOL"
        case .same: return "Same"
        }
    }
}

extension ActivityItem {
    /// Who reacted with what. Everyone in `cheersUserIDs` is in here; 🎉 unless they picked another.
    var reactions: [String: Reaction] {
        var picked: [String: Reaction] = [:]
        for entry in reactionEntries ?? [] {
            let parts = entry.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2, let r = Reaction(rawValue: parts[1]) { picked[parts[0]] = r }
        }
        var all: [String: Reaction] = [:]
        for id in cheersUserIDs { all[id] = picked[id] ?? .cheers }
        return all
    }

    private static let timePrefix = "at:"

    /// When each person reacted, for reactions left from 2.6.1 on.
    var reactionTimes: [String: Date] {
        var times: [String: Date] = [:]
        for entry in reactionEntries ?? [] {
            let parts = entry.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2, parts[1].hasPrefix(Self.timePrefix),
               let t = TimeInterval(parts[1].dropFirst(Self.timePrefix.count)) {
                times[parts[0]] = Date(timeIntervalSince1970: t)
            }
        }
        return times
    }

    /// Most-used first, for the little summary on a post ("🔥🎉 4").
    var topReactions: [Reaction] {
        let counts = Dictionary(grouping: reactions.values, by: { $0 }).mapValues(\.count)
        return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.rawValue < $1.key.rawValue }.map(\.key)
    }

    /// Sets (or with nil, clears) one person's reaction, keeping both fields in step.
    static func applying(
        _ reaction: Reaction?, by userID: String,
        cheers: [String], entries: [String]?, at date: Date = Date()
    ) -> (cheers: [String], entries: [String]) {
        var cheers = cheers.filter { $0 != userID }
        var entries = (entries ?? []).filter { !$0.hasPrefix(userID + "|") }
        // Drop entries for people who un-reacted from an older app version.
        let live = Set(cheers)
        entries = entries.filter { e in e.split(separator: "|").first.map { live.contains(String($0)) } ?? false }
        if let reaction {
            cheers.append(userID)
            if reaction != .cheers { entries.append("\(userID)|\(reaction.rawValue)") }
            entries.append("\(userID)|\(timePrefix)\(Int(date.timeIntervalSince1970))")
        }
        return (cheers, entries)
    }
}
