import Foundation
import UIKit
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
    /// Android people seen on the Global photo feed (usually not friends), by user ID string.
    private(set) var globalAuthors: [String: UserProfile] = [:]

    private init() {}

    // MARK: IDs

    func isBridged(userID: String) -> Bool {
        profiles[userID] != nil || globalAuthors[userID] != nil || blockedConnectionIDs[userID] != nil
    }

    /// An Android person, friend or not, as the views know them.
    func person(_ userID: String) -> UserProfile? { profiles[userID] ?? globalAuthors[userID] }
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
            // Friends' Global photos too, with their image, as CloudKit friends' are.
            let rows: [ActivityRow] = try await client.from("activities")
                .select("id, user_id, type, visibility, payload, created_at, is_global_photo, photo_path")
                .neq("user_id", value: me.uuidString)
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
                var payload = (try? JSONDecoder().decode(ActivityPayload.self, from: JSONEncoder().encode(row.payload))) ?? ActivityPayload()
                if let path = row.photoPath {
                    payload.photoURL = Self.photoPrefix + path
                    payload.hasPhoto = true
                }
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
                    isGlobalPhoto: row.isGlobalPhoto ?? false,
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

    /// Copies this person's post to Supabase (same ID) so Android friends see it. A
    /// Global photo goes with its image, so it's on Android's Global feed too.
    func mirror(_ activity: ActivityItem, photo: UIImage? = nil) {
        guard activity.visibility != .onlyMe else { return }
        Task { await mirrorNow(activity, photo: photo) }
    }

    @discardableResult
    private func mirrorNow(_ activity: ActivityItem, photo: UIImage?) async -> Bool {
        guard let me = await supabase.ensureSession() else { return false }
        var payload = activity.payload
        payload.photoURL = nil  // CloudKit asset URLs mean nothing on Android.
        var photoPath: String?
        if activity.isGlobalPhoto, let photo, let data = Self.jpeg(photo) {
            let path = "\(me.uuidString.lowercased())/\(activity.id.uuidString.lowercased()).jpg"
            do {
                try await client.storage.from(Self.photoBucket).upload(
                    path, data: data, options: FileOptions(contentType: "image/jpeg", upsert: true)
                )
                photoPath = path
            } catch {
                AppLogger.supabase.error("Bridge: uploading Global photo failed: \(error.localizedDescription)")
            }
        }
        do {
            try await client.from("activities").upsert(NewActivity(
                id: activity.id,
                userID: me,
                type: activity.type.rawValue,
                visibility: activity.visibility.rawValue,
                payload: payload,
                isGlobalPhoto: activity.isGlobalPhoto && photoPath != nil,
                photoPath: photoPath
            ), onConflict: "id").execute()
            return true
        } catch {
            AppLogger.supabase.error("Bridge: mirroring post failed: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: Global photos

    static let photoBucket = "activity-photos"
    /// What `ActivityPayload.photoURL` holds for a photo stored in Supabase.
    static let photoPrefix = "sb:"

    private static func jpeg(_ image: UIImage) -> Data? {
        // Same size and quality as the CloudKit upload, capped so Android isn't pulling 12MP.
        let maxSide: CGFloat = 1600
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        guard scale < 1 else { return image.jpegData(compressionQuality: 0.6) }
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.6)
    }

    /// Android people's Global photos, newest first. iPhone people's come from CloudKit.
    func globalPhotos(limit: Int = 60) async -> [ActivityItem] {
        guard let me = await supabase.ensureSession() else { return [] }
        do {
            let rows: [GlobalPhotoRow] = try await client
                .rpc("global_photos", params: GlobalPhotosParams(maxRows: limit))
                .execute().value
            let android = rows.filter { $0.platform == "android" && $0.userID != me }
            let ids = android.map(\.id)
            let cheers = ids.isEmpty ? [] : await loadCheers(ids)
            let byActivity = Dictionary(grouping: cheers, by: \.activityID)
            return android.compactMap { row in
                let uid = row.userID.uuidString
                if globalAuthors[uid] == nil {
                    var p = UserProfile(from: UserIdentity(id: row.userID, displayName: row.displayName, friendCode: ""))
                    p.profileEmoji = row.profileEmoji
                    p.isPremium = row.isPremium
                    globalAuthors[uid] = p
                }
                var payload = (try? JSONDecoder().decode(ActivityPayload.self, from: JSONEncoder().encode(row.payload))) ?? ActivityPayload()
                guard payload.drinkType != nil || row.payload.objectValue?["drinkType"] == nil else { return nil }
                payload.photoURL = Self.photoPrefix + row.photoPath
                payload.hasPhoto = true
                let rows = byActivity[row.id] ?? []
                let cheering = rows.map { local($0.userID, me: me) }
                return ActivityItem(
                    id: row.id,
                    userID: uid,
                    displayName: row.displayName,
                    type: .drinkLog,
                    timestamp: Self.date(row.createdAt),
                    payload: payload,
                    cheersCount: cheering.count,
                    cheersUserIDs: cheering,
                    reactionEntries: rows.compactMap { c in
                        guard let r = c.reaction, r != Reaction.cheers.rawValue, Reaction(rawValue: r) != nil else { return nil }
                        return "\(local(c.userID, me: me))|\(r)"
                    },
                    isPremium: row.isPremium,
                    isGlobalPhoto: true,
                    visibility: .public,
                    profileEmoji: row.profileEmoji
                )
            }
        } catch {
            AppLogger.supabase.error("Bridge: loading Global photos failed: \(error.localizedDescription)")
            return []
        }
    }

    /// A Global poster's full profile if it's public; otherwise just their name and emoji.
    func globalAuthorProfile(_ userID: String) async -> UserProfile? {
        guard let fallback = globalAuthors[userID] else { return nil }
        guard await supabase.ensureSession() != nil,
              let row: RemoteProfile = try? await client.from("profiles")
                .select(RemoteProfile.columns).eq("id", value: userID).single()
                .execute().value else { return fallback }
        let full = row.userProfile
        globalAuthors[userID] = full
        return full
    }

    /// The image for an `sb:` photo reference.
    func photo(path: String) async -> UIImage? {
        guard await supabase.ensureSession() != nil else { return nil }
        let data = try? await client.storage.from(Self.photoBucket).download(path: path)
        return data.flatMap(UIImage.init(data:))
    }

    /// Copies this person's recent Global photos (made before 2.6.1) once, so Android's
    /// Global feed starts with them. `photo` loads each one's CloudKit image.
    func backfillGlobalPhotos(_ posts: [ActivityItem], photo: (ActivityItem) async -> UIImage?) async {
        let key = "bridge.backfilledGlobalPhotos"
        var done = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        let cutoff = Date().addingTimeInterval(-30 * 24 * 3600)
        for post in posts where post.isGlobalPhoto && post.timestamp > cutoff && !done.contains(post.id.uuidString) {
            guard let image = await photo(post) else { continue }
            if await mirrorNow(post, photo: image) {
                done.insert(post.id.uuidString)
                UserDefaults.standard.set(Array(done), forKey: key)
            }
        }
    }

    /// An iPhone person's Global photo reported on iPhone: CloudKit hides it there, and
    /// this hides the Supabase copy from Android's feed. Quietly does nothing if it was
    /// never copied.
    func reportMirrored(activityID: UUID, reason: String, details: String?) async {
        guard let me = await supabase.ensureSession() else { return }
        struct Owner: Decodable { let user_id: UUID }
        guard let owner: Owner = try? await client.from("activities")
            .select("user_id").eq("id", value: activityID.uuidString).single()
            .execute().value, owner.user_id != me else { return }
        await report(activityID: activityID, reportedUserID: owner.user_id.uuidString, reason: reason, details: details)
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
        globalAuthors = [:]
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
    var isGlobalPhoto: Bool?
    var photoPath: String?

    enum CodingKeys: String, CodingKey {
        case id, type, visibility, payload
        case userID = "user_id"
        case createdAt = "created_at"
        case isGlobalPhoto = "is_global_photo"
        case photoPath = "photo_path"
    }
}

private struct NewActivity: Encodable {
    let id: UUID
    let userID: UUID
    let type: String
    let visibility: String
    let payload: ActivityPayload
    var isGlobalPhoto = false
    /// Left out when nil, so re-mirroring a post doesn't drop a photo it already has.
    var photoPath: String?

    enum CodingKeys: String, CodingKey {
        case id, type, visibility, payload
        case userID = "user_id"
        case isGlobalPhoto = "is_global_photo"
        case photoPath = "photo_path"
    }
}

private struct GlobalPhotosParams: Encodable {
    let maxRows: Int
    enum CodingKeys: String, CodingKey { case maxRows = "max_rows" }
}

private struct GlobalPhotoRow: Decodable {
    let id: UUID
    let userID: UUID
    let payload: AnyJSON
    let photoPath: String
    let createdAt: String
    let displayName: String
    let profileEmoji: String?
    let isPremium: Bool
    let platform: String

    enum CodingKeys: String, CodingKey {
        case id, payload, platform
        case userID = "user_id"
        case photoPath = "photo_path"
        case createdAt = "created_at"
        case displayName = "display_name"
        case profileEmoji = "profile_emoji"
        case isPremium = "is_premium"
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
