import Foundation
import CloudKit
import Supabase

/// Cross-platform friends while iPhone social still lives in CloudKit.
///
/// iPhone-to-iPhone friends, requests and posts stay in CloudKit, unchanged (pushes
/// and older app versions keep working). Friends on Android live in Supabase; this
/// bridge loads them, turns them into the CloudKit-era models the views already use,
/// and mirrors this person's posts to Supabase so Android friends can see them.
///
/// IDs: an Android person's `userIDString` is their Supabase user ID. This person
/// keeps their CloudKit-era ID in the views; `local(_:)` / `remote(_:)` translate.
@MainActor
final class SocialBridge {
    static let shared = SocialBridge()

    private var supabase: SupabaseService { .shared }
    private var client: SupabaseClient { supabase.client }

    /// This person's CloudKit-era user ID, as the views know it.
    var legacyUserID: String?

    /// Android people seen in Supabase, by Supabase user ID string.
    private(set) var profiles: [String: UserProfile] = [:]
    /// Supabase connection ID for each bridged friend (by their user ID string).
    private var friendConnectionIDs: [String: UUID] = [:]
    /// Bridged pending requests (incoming and sent), by connection ID.
    private(set) var connections: [UUID: FriendConnection] = [:]
    /// People this person blocked in Supabase, by their user ID string.
    private var blockedConnectionIDs: [String: UUID] = [:]

    private init() {}

    // MARK: IDs

    func isBridged(userID: String) -> Bool { profiles[userID] != nil || blockedConnectionIDs[userID] != nil }
    func isBridged(connection: FriendConnection) -> Bool { connections[connection.id] != nil }

    /// Supabase user ID → the ID the views use.
    private func local(_ id: UUID, me: UUID) -> String {
        id == me ? (legacyUserID ?? id.uuidString) : id.uuidString
    }

    // MARK: Friends

    struct Snapshot {
        var friends: [UserProfile] = []
        var incoming: [FriendConnection] = []
        var sent: [FriendConnection] = []
    }

    /// Everything this person has in Supabase. Empty if Supabase can't be reached.
    func load() async -> Snapshot {
        guard let me = await supabase.ensureSession() else { return Snapshot() }
        do {
            let rows: [ConnectionRow] = try await client.from("friend_connections").select().execute().value
            let others = Set(rows.map { $0.requesterID == me ? $0.targetID : $0.requesterID })
            var loaded: [String: UserProfile] = [:]
            if !others.isEmpty {
                let people: [RemoteProfile] = try await client.from("profiles")
                    .select(RemoteProfile.columns)
                    .in("id", values: others.map(\.uuidString))
                    .execute().value
                for p in people { loaded[p.id.uuidString] = p.userProfile }
            }
            profiles.merge(loaded) { _, new in new }

            var snapshot = Snapshot()
            friendConnectionIDs = [:]
            connections = [:]
            blockedConnectionIDs = [:]
            for row in rows {
                let other = row.requesterID == me ? row.targetID : row.requesterID
                switch row.status {
                case "blocked":
                    if row.blockedBy == me { blockedConnectionIDs[other.uuidString] = row.id }
                case "accepted":
                    guard let profile = loaded[other.uuidString] else { continue }
                    friendConnectionIDs[other.uuidString] = row.id
                    snapshot.friends.append(profile)
                default:
                    guard loaded[other.uuidString] != nil else { continue }
                    let connection = FriendConnection(
                        id: row.id,
                        requesterID: local(row.requesterID, me: me),
                        targetID: local(row.targetID, me: me),
                        status: .pending,
                        createdAt: Self.date(row.createdAt)
                    )
                    connections[row.id] = connection
                    if row.targetID == me { snapshot.incoming.append(connection) } else { snapshot.sent.append(connection) }
                }
            }
            return snapshot
        } catch {
            AppLogger.supabase.error("Bridge: loading friends failed: \(error.localizedDescription)")
            return Snapshot()
        }
    }

    /// Someone on Android with this friend code. iPhone people are found in CloudKit first.
    func lookup(friendCode code: String) async -> UserProfile? {
        guard await supabase.ensureSession() != nil else { return nil }
        let clean = code.uppercased().filter { $0.isLetter || $0.isNumber }
        do {
            let rows: [RemoteProfile] = try await client.from("profiles")
                .select(RemoteProfile.columns)
                .eq("friend_code", value: clean)
                .eq("platform", value: "android")
                .limit(1)
                .execute().value
            guard let p = rows.first else { return nil }
            profiles[p.id.uuidString] = p.userProfile
            return p.userProfile
        } catch {
            AppLogger.supabase.error("Bridge: friend code lookup failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// Top public Android profiles for the global leaderboard. iPhone people come from
    /// CloudKit (their Supabase mirror would double them up).
    func globalLeaderboard(sortKey: String, limit: Int = 100) async -> [UserProfile] {
        let columns = [
            "currentStreak": "current_streak", "weeklyDrinks": "weekly_drinks", "weeklyOunces": "weekly_ounces",
            "monthlyDrinks": "monthly_drinks", "monthlyOunces": "monthly_ounces",
            "allTimeDrinks": "all_time_drinks", "allTimeOunces": "all_time_ounces",
        ]
        guard let column = columns[sortKey], await supabase.ensureSession() != nil else { return [] }
        do {
            let rows: [RemoteProfile] = try await client.from("profiles")
                .select(RemoteProfile.columns)
                .eq("platform", value: "android")
                .eq("is_public", value: true)
                .eq("is_suspicious", value: false)
                .order(column, ascending: false)
                .limit(limit)
                .execute().value
            let people = rows.map(\.userProfile)
            // Known, so tapping one or sending a request goes through Supabase.
            for p in people { profiles[p.userIDString] = p }
            return people
        } catch {
            AppLogger.supabase.error("Bridge: global leaderboard failed: \(error.localizedDescription)")
            return []
        }
    }

    func sendRequest(to profile: UserProfile) async throws {
        guard let me = await supabase.ensureSession() else { throw BridgeError.offline }
        try await client.from("friend_connections")
            .insert(NewConnection(id: UUID(), requesterID: me, targetID: profile.id))
            .execute()
    }

    func accept(_ connection: FriendConnection) async throws {
        try await client.from("friend_connections")
            .update(["status": "accepted"])
            .eq("id", value: connection.id.uuidString)
            .execute()
    }

    /// Decline, cancel or unfriend.
    func remove(connectionID: UUID) async throws {
        try await client.from("friend_connections").delete().eq("id", value: connectionID.uuidString).execute()
    }

    func removeFriend(userID: String) async throws {
        guard let id = friendConnectionIDs[userID] else { throw BridgeError.notFound }
        try await remove(connectionID: id)
        friendConnectionIDs[userID] = nil
    }

    func block(userID: String) async throws {
        guard let me = await supabase.ensureSession(), let target = UUID(uuidString: userID) else { throw BridgeError.offline }
        // Blocking needs a connection row; make one first if there isn't one.
        var id = friendConnectionIDs[userID] ?? connections.values.first { $0.requesterID == userID || $0.targetID == userID }?.id
        if id == nil {
            let new = NewConnection(id: UUID(), requesterID: me, targetID: target)
            try await client.from("friend_connections").insert(new).execute()
            id = new.id
        }
        guard let id else { return }
        try await client.from("friend_connections")
            .update(BlockUpdate(status: "blocked", blockedBy: me))
            .eq("id", value: id.uuidString)
            .execute()
        friendConnectionIDs[userID] = nil
        blockedConnectionIDs[userID] = id
    }

    func unblock(userID: String) async throws {
        guard let id = blockedConnectionIDs[userID] else { return }
        try await remove(connectionID: id)
        blockedConnectionIDs[userID] = nil
    }

    var blockedUsers: [BlockedUser] {
        blockedConnectionIDs.map { userID, id in
            BlockedUser(
                userID: userID,
                displayName: profiles[userID]?.displayName ?? "Unknown User",
                recordID: CKRecord.ID(recordName: id.uuidString)
            )
        }
    }

    var blockedUserIDs: Set<String> { Set(blockedConnectionIDs.keys) }

    // MARK: Feed

    /// Posts by Android friends, plus Android cheers on this person's own posts.
    struct FeedSnapshot {
        var items: [ActivityItem] = []
        /// Extra cheering user IDs on this person's posts, by activity ID.
        var cheersOnMine: [UUID: [String]] = [:]
        /// Android friends' reactions on this person's posts, for the inbox and the summary.
        var reactionsOnMine: [UUID: [BridgedReaction]] = [:]
    }

    func loadFeed(myActivityIDs: [UUID]) async -> FeedSnapshot {
        guard let me = await supabase.ensureSession() else { return FeedSnapshot() }
        do {
            // RLS returns own posts and friends' Friends/Public posts. Own posts are
            // already in CloudKit, so only other people's come from here.
            let rows: [ActivityRow] = try await client.from("activities")
                .select("id, user_id, type, visibility, payload, created_at")
                .neq("user_id", value: me.uuidString)
                .eq("is_global_photo", value: false)
                .order("created_at", ascending: false)
                .limit(Constants.Sync.activityFeedLimit)
                .execute().value
            let ids = rows.map(\.id) + myActivityIDs
            let cheers = ids.isEmpty ? [] : await loadCheers(ids)
            let cheersByActivity = Dictionary(grouping: cheers, by: \.activityID)
                .mapValues { $0.map { local($0.userID, me: me) } }
            let rowsByActivity = Dictionary(grouping: cheers, by: \.activityID)
            func entries(_ id: UUID) -> [String] {
                (rowsByActivity[id] ?? []).compactMap { c in
                    guard let r = c.reaction, r != Reaction.cheers.rawValue, Reaction(rawValue: r) != nil else { return nil }
                    return "\(local(c.userID, me: me))|\(r)"
                }
            }

            var snapshot = FeedSnapshot()
            for row in rows {
                let author = profiles[row.userID.uuidString]
                // Only Android friends here: iPhone friends' posts already come from CloudKit.
                guard let author, let type = ActivityType(rawValue: row.type) else { continue }
                let payload = (try? JSONDecoder().decode(ActivityPayload.self, from: JSONEncoder().encode(row.payload))) ?? ActivityPayload()
                let cheering = cheersByActivity[row.id] ?? []
                snapshot.items.append(ActivityItem(
                    id: row.id,
                    userID: row.userID.uuidString,
                    displayName: author.displayName,
                    type: type,
                    timestamp: Self.date(row.createdAt),
                    payload: payload,
                    cheersCount: cheering.count,
                    cheersUserIDs: cheering,
                    reactionEntries: entries(row.id),
                    isPremium: author.isPremium,
                    visibility: PostVisibility(rawValue: row.visibility) ?? .friends,
                    profileEmoji: author.profileEmoji
                ))
            }
            for id in myActivityIDs {
                // Cheers from Android friends; CloudKit already counts iPhone friends' cheers.
                let fromAndroid = (cheersByActivity[id] ?? []).filter { profiles[$0] != nil }
                if !fromAndroid.isEmpty { snapshot.cheersOnMine[id] = fromAndroid }
                let reactions = (rowsByActivity[id] ?? []).compactMap { c -> BridgedReaction? in
                    let uid = local(c.userID, me: me)
                    guard profiles[uid] != nil else { return nil }
                    return BridgedReaction(
                        userID: uid,
                        reaction: c.reaction.flatMap(Reaction.init(rawValue:)) ?? .cheers,
                        date: c.createdAt.map(Self.date)
                    )
                }
                if !reactions.isEmpty { snapshot.reactionsOnMine[id] = reactions }
            }
            return snapshot
        } catch {
            AppLogger.supabase.error("Bridge: loading feed failed: \(error.localizedDescription)")
            return FeedSnapshot()
        }
    }

    /// Copies this person's post to Supabase (same ID) so Android friends see it.
    func mirror(_ activity: ActivityItem) {
        guard activity.visibility != .onlyMe else { return }
        Task {
            guard let me = await supabase.ensureSession() else { return }
            var payload = activity.payload
            payload.photoURL = nil  // CloudKit asset URLs mean nothing on Android.
            do {
                try await client.from("activities").upsert(NewActivity(
                    id: activity.id,
                    userID: me,
                    type: activity.type.rawValue,
                    visibility: activity.visibility.rawValue,
                    payload: payload
                ), onConflict: "id").execute()
            } catch {
                AppLogger.supabase.error("Bridge: mirroring post failed: \(error.localizedDescription)")
            }
        }
    }

    func deleteMirrored(drinkEntryID: String) {
        Task {
            guard let me = await supabase.ensureSession() else { return }
            _ = try? await client.from("activities").delete()
                .eq("user_id", value: me.uuidString)
                .eq("payload->>drinkEntryID", value: drinkEntryID)
                .execute()
        }
    }

    struct BridgedReaction {
        let userID: String
        let reaction: Reaction
        let date: Date?
    }

    /// Cheers with their reaction; before the reactions migration is live, plain cheers.
    private func loadCheers(_ ids: [UUID]) async -> [CheerRow] {
        let values = ids.map(\.uuidString)
        if let rows: [CheerRow] = try? await client.from("cheers")
            .select("activity_id, user_id, reaction, created_at")
            .in("activity_id", values: values)
            .execute().value {
            return rows
        }
        return (try? await client.from("cheers")
            .select("activity_id, user_id, created_at")
            .in("activity_id", values: values)
            .execute().value) ?? []
    }

    /// Sets (nil removes) this person's reaction on an Android post.
    func setReaction(activityID: UUID, reaction: Reaction?) async {
        guard let me = await supabase.ensureSession() else { return }
        do {
            try await client.from("cheers").delete()
                .eq("activity_id", value: activityID.uuidString)
                .eq("user_id", value: me.uuidString)
                .execute()
            guard let reaction else { return }
            do {
                try await client.from("cheers")
                    .insert(CheerRow(activityID: activityID, userID: me, reaction: reaction.rawValue))
                    .execute()
            } catch {
                // Reactions column not deployed yet: still count it, as a cheer.
                try await client.from("cheers").insert(CheerRow(activityID: activityID, userID: me)).execute()
            }
        } catch {
            AppLogger.supabase.error("Bridge: reaction failed: \(error.localizedDescription)")
        }
    }

    func report(activityID: UUID, reportedUserID: String, reason: String, details: String?) async {
        guard let me = await supabase.ensureSession(), let reported = UUID(uuidString: reportedUserID) else { return }
        do {
            try await client.from("content_reports").insert(NewReport(
                reportedActivityID: activityID,
                reportedUserID: reported,
                reporterUserID: me,
                reason: reason,
                details: details.map { String($0.prefix(500)) }
            )).execute()
        } catch {
            AppLogger.supabase.error("Bridge: report failed: \(error.localizedDescription)")
        }
    }

    func clear() {
        profiles = [:]
        friendConnectionIDs = [:]
        connections = [:]
        blockedConnectionIDs = [:]
    }

    // MARK: Helpers

    enum BridgeError: LocalizedError {
        case offline, notFound
        var errorDescription: String? {
            switch self {
            case .offline: return "Couldn't reach the server. Check your connection."
            case .notFound: return "Couldn't find that friend."
            }
        }
    }

    /// Postgres timestamps (`2026-12-16T03:45:54.676494+00:00`). Fractions are trimmed
    /// to milliseconds, which is all ISO8601DateFormatter takes.
    static func date(_ s: String) -> Date {
        let trimmed = s.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: trimmed) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: trimmed) ?? Date()
    }
}

// MARK: - Rows

private struct ConnectionRow: Decodable {
    let id: UUID
    let requesterID: UUID
    let targetID: UUID
    let status: String
    let blockedBy: UUID?
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, status
        case requesterID = "requester_id"
        case targetID = "target_id"
        case blockedBy = "blocked_by"
        case createdAt = "created_at"
    }
}

private struct NewConnection: Encodable {
    let id: UUID
    let requesterID: UUID
    let targetID: UUID
    enum CodingKeys: String, CodingKey {
        case id
        case requesterID = "requester_id"
        case targetID = "target_id"
    }
}

private struct BlockUpdate: Encodable {
    let status: String
    let blockedBy: UUID
    enum CodingKeys: String, CodingKey {
        case status
        case blockedBy = "blocked_by"
    }
}

private struct RemoteProfile: Decodable {
    static let columns = "id, display_name, friend_code, is_public, current_streak, weekly_drinks, weekly_ounces, monthly_drinks, monthly_ounces, all_time_drinks, all_time_ounces, is_premium, earned_badge_ids, profile_emoji"

    let id: UUID
    let displayName: String
    let friendCode: String
    let isPublic: Bool
    let currentStreak: Int
    let weeklyDrinks: Int
    let weeklyOunces: Double
    let monthlyDrinks: Int
    let monthlyOunces: Double
    let allTimeDrinks: Int
    let allTimeOunces: Double
    let isPremium: Bool
    let earnedBadgeIds: [String]
    let profileEmoji: String?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case friendCode = "friend_code"
        case isPublic = "is_public"
        case currentStreak = "current_streak"
        case weeklyDrinks = "weekly_drinks"
        case weeklyOunces = "weekly_ounces"
        case monthlyDrinks = "monthly_drinks"
        case monthlyOunces = "monthly_ounces"
        case allTimeDrinks = "all_time_drinks"
        case allTimeOunces = "all_time_ounces"
        case isPremium = "is_premium"
        case earnedBadgeIds = "earned_badge_ids"
        case profileEmoji = "profile_emoji"
    }

    var userProfile: UserProfile {
        var p = UserProfile(from: UserIdentity(id: id, displayName: displayName, friendCode: friendCode))
        p.isPublic = isPublic
        p.currentStreak = currentStreak
        p.weeklyDrinks = weeklyDrinks
        p.weeklyOunces = weeklyOunces
        p.monthlyDrinks = monthlyDrinks
        p.monthlyOunces = monthlyOunces
        p.allTimeDrinks = allTimeDrinks
        p.allTimeOunces = allTimeOunces
        p.isPremium = isPremium
        p.earnedBadgeIDs = earnedBadgeIds
        p.profileEmoji = profileEmoji
        return p
    }
}

private struct ActivityRow: Decodable {
    let id: UUID
    let userID: UUID
    let type: String
    let visibility: String
    let payload: AnyJSON
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, type, visibility, payload
        case userID = "user_id"
        case createdAt = "created_at"
    }
}

private struct NewActivity: Encodable {
    let id: UUID
    let userID: UUID
    let type: String
    let visibility: String
    let payload: ActivityPayload

    enum CodingKeys: String, CodingKey {
        case id, type, visibility, payload
        case userID = "user_id"
    }
}

private struct CheerRow: Codable {
    let activityID: UUID
    let userID: UUID
    /// nil before the reactions migration, and from rows written by older apps.
    var reaction: String? = nil
    var createdAt: String? = nil
    enum CodingKeys: String, CodingKey {
        case activityID = "activity_id"
        case userID = "user_id"
        case reaction
        case createdAt = "created_at"
    }
}

private struct NewReport: Encodable {
    let reportedActivityID: UUID
    let reportedUserID: UUID
    let reporterUserID: UUID
    let reason: String
    let details: String?
    enum CodingKeys: String, CodingKey {
        case reason, details
        case reportedActivityID = "reported_activity_id"
        case reportedUserID = "reported_user_id"
        case reporterUserID = "reporter_user_id"
    }
}
