import Foundation
import SwiftUI
import UIKit
import CloudKit
import Combine
import os

@MainActor
class ActivityFeedService: ObservableObject {
    @Published var activities: [ActivityItem] = []
    @Published private(set) var isLoading = false
    @Published var sharingPreferences: UserSharingPreferences

    /// Emits when a global photo activity is posted (for GlobalFeedService to pick up)
    let globalPhotoPosted = PassthroughSubject<ActivityItem, Never>()

    /// Emits when cheers are updated (activityID, newCount, newUserIDs)
    /// Android friends' reactions on my posts, with when they reacted (Supabase knows; CloudKit doesn't).
    @Published private(set) var androidReactionsOnMine: [UUID: [SocialBridge.BridgedReaction]] = [:]

    /// (activity, count, who reacted, reaction entries): keeps the Global feed in step.
    let cheersUpdated = PassthroughSubject<(UUID, Int, [String], [String]), Never>()

    private let cloudKitManager: CloudKitManager
    private let preferencesKey = "UserSharingPreferences"
    private var friendIDs: [String] = []
    private var currentUserID: String?
    var myUserID: String? { currentUserID }
    private var currentProfilePhotoID: String?
    private var currentProfileEmoji: String?
    private var blockedUserIDs: Set<String> = []
    private var photoCache: [String: UIImage] = [:]
    /// Drink entry ID → photo record for all my posts. Filled by the first lookup that needs it.
    private var allPhotoRefs: [String: String]?

    init(cloudKitManager: CloudKitManager) {
        self.cloudKitManager = cloudKitManager
        self.sharingPreferences = Self.loadPreferences()
    }

    // MARK: - Configure

    private var avatarMap: [String: (photoID: String?, emoji: String?)] = [:]

    func configure(currentUserID: String, friendIDs: [String], profilePhotoID: String? = nil, profileEmoji: String? = nil) {
        self.currentUserID = currentUserID
        self.friendIDs = friendIDs
        self.currentProfilePhotoID = profilePhotoID
        self.currentProfileEmoji = profileEmoji
        avatarMap[currentUserID] = (profilePhotoID, profileEmoji)
    }

    func updateAvatarMap(from profiles: [UserProfile]) {
        for profile in profiles {
            avatarMap[profile.userIDString] = (profile.profilePhotoID, profile.profileEmoji)
        }
    }

    func configure(blockedUserIDs: Set<String>) {
        self.blockedUserIDs = blockedUserIDs
        // Remove any existing activities from blocked users
        activities.removeAll { blockedUserIDs.contains($0.userID) }
    }

    // MARK: - Fetch Activities

    private var isCurrentlyFetching = false
    private var lastFetchDate: Date?
    private var lastFetchKey: String?
    private let freshnessWindow: TimeInterval = 30

    private func makeFetchKey() -> String {
        let sortedFriends = friendIDs.sorted().joined(separator: ",")
        return "\(currentUserID ?? "")|\(sortedFriends)"
    }

    func fetchActivities(force: Bool = false) async {
        AppLogger.activity.debug("fetchActivities called (force: \(force))")
        AppLogger.activity.debug("currentUserID: \(self.currentUserID ?? "nil")")
        AppLogger.activity.debug("friendIDs: \(self.friendIDs)")

        #if DEBUG
        // Don't overwrite fake data
        if isUsingFakeData {
            AppLogger.activity.debug("Using fake data, skipping fetch")
            return
        }
        #endif

        // Need at least current user to fetch
        guard currentUserID != nil || !friendIDs.isEmpty else {
            AppLogger.activity.debug("No userID or friends, skipping fetch")
            // Don't clear activities - keep any locally posted ones
            return
        }

        // Freshness gate: skip if same config was fetched recently
        let fetchKey = makeFetchKey()
        if !force, let lastKey = lastFetchKey, lastKey == fetchKey,
           let lastDate = lastFetchDate,
           Date().timeIntervalSince(lastDate) < freshnessWindow {
            AppLogger.activity.debug("Skipping fetch - data is fresh (\(Int(Date().timeIntervalSince(lastDate)))s old)")
            return
        }

        // Prevent redundant concurrent fetches
        guard !isCurrentlyFetching else { return }
        isCurrentlyFetching = true
        isLoading = true
        defer {
            isLoading = false
            isCurrentlyFetching = false
        }

        do {
            // Fetch public activities (friends + own public/friends posts)
            let publicRecords = try await fetchActivityRecords()
            AppLogger.activity.info("Fetched \(publicRecords.count) public records from CloudKit")

            // Fetch private activities (Only Me posts)
            let privateRecords = (try? await cloudKitManager.fetchFromPrivate(
                recordType: ActivityItem.recordType
            )) ?? []
            AppLogger.activity.info("Fetched \(privateRecords.count) private records from CloudKit")

            let allRecords = publicRecords + privateRecords
            var fetchedActivities = allRecords.compactMap { ActivityItem(from: $0) }
                .filter { !blockedUserIDs.contains($0.userID) }
                .filter { $0.visibility != .onlyMe || $0.userID == currentUserID }

            // Friends on Android post to Supabase; cheers from them land there too.
            let bridged = await loadBridgedFeed(mine: fetchedActivities.filter { $0.userID == currentUserID }.map(\.id))
            for index in fetchedActivities.indices {
                if let extra = bridged.cheersOnMine[fetchedActivities[index].id] {
                    let ids = fetchedActivities[index].cheersUserIDs
                    let added = extra.filter { !ids.contains($0) }
                    fetchedActivities[index].cheersUserIDs += added
                    fetchedActivities[index].cheersCount += added.count
                }
                if let reactions = bridged.reactionsOnMine[fetchedActivities[index].id] {
                    let extra = reactions.filter { $0.reaction != .cheers }.map { "\($0.userID)|\($0.reaction.rawValue)" }
                    if !extra.isEmpty { fetchedActivities[index].reactionEntries = (fetchedActivities[index].reactionEntries ?? []) + extra }
                }
            }
            androidReactionsOnMine = bridged.reactionsOnMine
            // Global photos posted before 2.6.1 aren't on Android's Global feed yet: copy
            // the last 30 days' once.
            let myGlobal = fetchedActivities.filter { $0.userID == currentUserID && $0.isGlobalPhoto }
            if !myGlobal.isEmpty, !UserDefaults.standard.bool(forKey: "screenshotDemo") {
                Task { [weak self] in
                    await SocialBridge.shared.backfillGlobalPhotos(myGlobal) { post in
                        guard let ref = post.payload.photoURL else { return nil }
                        return await self?.fetchPhoto(recordName: ref)
                    }
                }
            }
            fetchedActivities += bridged.items.filter { !blockedUserIDs.contains($0.userID) }
            AppLogger.activity.debug("Parsed \(fetchedActivities.count) activities")

            // Merge fetched activities with local ones (keep local activities that aren't in CloudKit yet)
            let fetchedIDs = Set(fetchedActivities.map { $0.id })
            let localOnlyActivities = activities.filter { !fetchedIDs.contains($0.id) }
            AppLogger.activity.debug("Local-only activities: \(localOnlyActivities.count)")

            // Refresh stale avatars from known profiles
            let refreshed = (fetchedActivities + localOnlyActivities).map { item -> ActivityItem in
                guard let avatar = avatarMap[item.userID] else { return item }
                var updated = item
                if updated.profilePhotoID != avatar.photoID { updated.profilePhotoID = avatar.photoID }
                if updated.profileEmoji != avatar.emoji { updated.profileEmoji = avatar.emoji }
                return updated
            }

            // Combine and sort by timestamp
            activities = refreshed
                .sorted { $0.timestamp > $1.timestamp }
            AppLogger.activity.info("Total activities after merge: \(self.activities.count)")

            lastFetchKey = fetchKey
            lastFetchDate = Date()
        } catch {
            AppLogger.activity.error("Failed to fetch activities: \(error.localizedDescription)")
            // Keep existing activities on error
        }
    }

    private func loadBridgedFeed(mine: [UUID]) async -> SocialBridge.FeedSnapshot {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "screenshotDemo") { return .init() }
        #endif
        return await SocialBridge.shared.loadFeed(myActivityIDs: mine)
    }

    private func fetchActivityRecords() async throws -> [CKRecord] {
        // Build list of user IDs to fetch (current user + friends)
        var allUserIDs = friendIDs
        if let currentID = currentUserID {
            allUserIDs.append(currentID)
        }

        guard !allUserIDs.isEmpty else {
            AppLogger.activity.debug("No user IDs to fetch activities for")
            return []
        }

        AppLogger.activity.debug("Fetching activities for userIDs: \(allUserIDs)")
        let predicate = NSPredicate(format: "userID IN %@", allUserIDs)
        let sortDescriptor = NSSortDescriptor(key: "timestamp", ascending: false)

        do {
            let records = try await cloudKitManager.fetchFromPublic(
                recordType: ActivityItem.recordType,
                predicate: predicate,
                sortDescriptors: [sortDescriptor],
                limit: Constants.Sync.activityFeedLimit
            )
            AppLogger.activity.debug("CloudKit returned \(records.count) ActivityItem records")
            return records
        } catch {
            AppLogger.activity.error("CloudKit fetch error: \(error.localizedDescription)")
            throw error
        }
    }

    // MARK: - Post Activities

    func postBadgeActivity(badge: Badge, userID: String, displayName: String, isPremium: Bool = false) async {
        AppLogger.activity.debug("postBadgeActivity called for badge: \(badge.title)")
        guard sharingPreferences.shareBadges else {
            AppLogger.activity.debug("Badge sharing disabled, skipping")
            return
        }

        let activity = ActivityItem(
            userID: userID,
            displayName: displayName,
            type: .badgeUnlock,
            payload: .forBadge(badge),
            isPremium: isPremium,
            profilePhotoID: currentProfilePhotoID,
            profileEmoji: currentProfileEmoji
        )

        await postActivity(activity)
    }

    func postStreakActivity(days: Int, userID: String, displayName: String, isPremium: Bool = false) async {
        AppLogger.activity.debug("postStreakActivity called for \(days) days")
        guard sharingPreferences.shareStreakMilestones else {
            AppLogger.activity.debug("Streak sharing disabled, skipping")
            return
        }

        // Only post for milestone streaks
        let milestones = [7, 30, 100, 365]
        guard milestones.contains(days) else {
            AppLogger.activity.debug("\(days) is not a milestone, skipping")
            return
        }

        AppLogger.activity.info("Posting streak milestone: \(days) days")
        let activity = ActivityItem(
            userID: userID,
            displayName: displayName,
            type: .streakMilestone,
            payload: .forStreak(days),
            isPremium: isPremium,
            profilePhotoID: currentProfilePhotoID,
            profileEmoji: currentProfileEmoji
        )

        await postActivity(activity)
    }

    func postDrinkActivity(type: DrinkType, note: String?, photo: UIImage?, userID: String, displayName: String, entryID: String, isPremium: Bool = false, rating: DrinkRating? = nil, ounces: Double? = nil, specialEdition: SpecialEdition? = nil, brand: BeverageBrand? = nil, stateCode: String? = nil, visibility: PostVisibility = .friends) async {
        AppLogger.activity.debug("postDrinkActivity called for type: \(type.displayName) visibility: \(visibility.rawValue)")

        // Enforce global privacy settings — these override the per-post picker
        var effectiveVisibility = visibility
        if !sharingPreferences.shareDrinkLogs && visibility != .onlyMe {
            effectiveVisibility = .onlyMe
        }

        let hasPhoto = photo != nil
        var photoURL: String? = nil
        var isGlobalPhoto = false

        // Only upload photo if sharing prefs allow it AND visibility is beyond Only Me
        if let photo = photo, sharingPreferences.showPhotosInFeed, effectiveVisibility != .onlyMe {
            photoURL = await uploadPhoto(photo)

            // Mark as global if user chose public visibility, global sharing is enabled, and photo is safe
            if effectiveVisibility == .public, sharingPreferences.sharePhotosGlobally, photoURL != nil {
                let verificationService = ImageVerificationService()
                let safetyResult = await verificationService.classifyForSafety(photo)
                isGlobalPhoto = safetyResult.isSafe
                if !safetyResult.isSafe {
                    AppLogger.activity.info("Photo blocked from global feed: \(safetyResult.flaggedCategories.joined(separator: ", "))")
                }
            }
        }

        let activity = ActivityItem(
            userID: userID,
            displayName: displayName,
            type: .drinkLog,
            payload: .forDrink(type: type, note: note, hasPhoto: hasPhoto, photoURL: photoURL, entryID: entryID, rating: rating, ounces: ounces, specialEdition: specialEdition, brand: brand, stateCode: stateCode),
            isPremium: isPremium,
            isGlobalPhoto: isGlobalPhoto,
            visibility: effectiveVisibility,
            profilePhotoID: currentProfilePhotoID,
            profileEmoji: currentProfileEmoji
        )

        // A Global photo goes to Supabase with its image, for Android's Global feed.
        await postActivity(activity, photo: isGlobalPhoto ? photo : nil)
    }

    /// Delete a drink activity when the drink entry is deleted
    func deleteDrinkActivity(entryID: String, userID: String) async {
        AppLogger.activity.debug("deleteDrinkActivity called for entryID: \(entryID)")

        // Remove from local list
        activities.removeAll { activity in
            activity.type == .drinkLog && activity.payload.drinkEntryID == entryID
        }
        SocialBridge.shared.deleteMirrored(drinkEntryID: entryID)

        // Try public DB first
        do {
            let predicate = NSPredicate(format: "entryID == %@ AND userID == %@", entryID, userID)
            let records = try await cloudKitManager.fetchFromPublic(
                recordType: ActivityItem.recordType,
                predicate: predicate,
                limit: 1
            )

            if let record = records.first {
                try await cloudKitManager.deleteFromPublic(recordID: record.recordID)
                AppLogger.activity.info("Deleted activity from public DB for entryID: \(entryID)")
                return
            }

            // Fallback: query by userID and check payload JSON (for older records without entryID field)
            let fallbackPredicate = NSPredicate(format: "userID == %@ AND type == %@", userID, ActivityType.drinkLog.rawValue)
            let fallbackRecords = try await cloudKitManager.fetchFromPublic(
                recordType: ActivityItem.recordType,
                predicate: fallbackPredicate,
                limit: 100
            )

            for record in fallbackRecords {
                if let payloadJSON = record["payloadJSON"] as? String,
                   let payloadData = payloadJSON.data(using: .utf8),
                   let payload = try? JSONDecoder().decode(ActivityPayload.self, from: payloadData),
                   payload.drinkEntryID == entryID {
                    try await cloudKitManager.deleteFromPublic(recordID: record.recordID)
                    AppLogger.activity.info("Deleted activity via fallback for entryID: \(entryID)")
                    return
                }
            }
        } catch {
            AppLogger.activity.error("Failed to delete from public DB: \(error.localizedDescription)")
        }

        // Try private DB (Only Me posts)
        do {
            let privateRecords = try await cloudKitManager.fetchFromPrivate(recordType: ActivityItem.recordType)
            for record in privateRecords {
                if let payloadJSON = record["payloadJSON"] as? String,
                   let payloadData = payloadJSON.data(using: .utf8),
                   let payload = try? JSONDecoder().decode(ActivityPayload.self, from: payloadData),
                   payload.drinkEntryID == entryID {
                    try await cloudKitManager.deleteFromPrivate(recordID: record.recordID)
                    AppLogger.activity.info("Deleted private activity for entryID: \(entryID)")
                    return
                }
            }
        } catch {
            AppLogger.activity.error("Failed to delete from private DB: \(error.localizedDescription)")
        }
    }

    private func uploadPhoto(_ image: UIImage) async -> String? {
        // Compress image for upload
        guard let imageData = image.jpegData(compressionQuality: 0.6) else {
            AppLogger.activity.error("Failed to compress image")
            return nil
        }

        // Create temporary file for CKAsset
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("jpg")

        do {
            try imageData.write(to: tempURL)

            // Create CKAsset and upload
            let asset = CKAsset(fileURL: tempURL)
            let record = CKRecord(recordType: "ActivityPhoto")
            record["photo"] = asset
            record["uploadedAt"] = Date()

            let savedRecord = try await cloudKitManager.saveToPublicAndReturn(record)

            // Clean up temp file
            try? FileManager.default.removeItem(at: tempURL)

            // Return the record ID as the photo reference
            return savedRecord.recordID.recordName
        } catch {
            AppLogger.activity.error("Failed to upload photo: \(error.localizedDescription)")
            try? FileManager.default.removeItem(at: tempURL)
            return nil
        }
    }

    func fetchPhoto(recordName: String) async -> UIImage? {
        #if DEBUG
        if recordName.hasPrefix(FakeGlobalFeed.photoPrefix) { return FakeGlobalFeed.photo(recordName) }
        #endif
        if let cached = photoCache[recordName] {
            return cached
        }
        if recordName.hasPrefix(SocialBridge.photoPrefix) {
            let image = await SocialBridge.shared.photo(path: String(recordName.dropFirst(SocialBridge.photoPrefix.count)))
            if let image { photoCache[recordName] = image }
            return image
        }

        do {
            let recordID = CKRecord.ID(recordName: recordName)
            guard let record = try await cloudKitManager.fetchFromPublic(recordID: recordID),
                  let asset = record["photo"] as? CKAsset,
                  let fileURL = asset.fileURL,
                  let data = try? Data(contentsOf: fileURL),
                  let image = UIImage(data: data) else {
                return nil
            }
            photoCache[recordName] = image
            return image
        } catch {
            AppLogger.activity.error("Failed to fetch photo: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Restoring entry photos

    enum EntryPhotoRestore {
        case restored(UIImage)
        /// No post of this drink has a photo, so there is no copy to bring back.
        case notShared
        case failed
    }

    /// Drinks sync between phones, but their photo files don't. If this drink's photo was
    /// shared, download that copy and save it back on this phone. `inBulk` reads all my posts
    /// once instead of looking each drink up.
    func restoreEntryPhoto(for entry: DrinkEntry, inBulk: Bool = false) async -> EntryPhotoRestore {
        guard let filename = entry.photoFilename else { return .notShared }
        if let local = PhotoStorage.loadPhoto(filename: filename) { return .restored(local) }
        guard let userID = currentUserID else { return .failed }

        do {
            guard let ref = try await sharedPhotoRef(entryID: entry.id.uuidString, userID: userID, inBulk: inBulk) else {
                return .notShared
            }
            let wasCached = photoCache[ref] != nil
            guard let image = await fetchPhoto(recordName: ref) else { return .failed }
            // On disk now, so a big export doesn't also hold every photo in memory.
            if PhotoStorage.savePhoto(image, filename: filename), !wasCached { photoCache[ref] = nil }
            return .restored(image)
        } catch {
            AppLogger.activity.error("Failed to restore entry photo: \(error.localizedDescription)")
            return .failed
        }
    }

    private func sharedPhotoRef(entryID: String, userID: String, inBulk: Bool) async throws -> String? {
        if !inBulk, let ref = try await postedPhotoRef(entryID: entryID, userID: userID) { return ref }

        // Older posts only have the entry ID inside their payload: read all of mine, once.
        if let allPhotoRefs { return allPhotoRefs[entryID] }
        var refs: [String: String] = [:]
        var cursor: CKQueryOperation.Cursor?
        repeat {
            let page = try await cloudKitManager.fetchFromPublicWithCursor(
                recordType: ActivityItem.recordType,
                predicate: NSPredicate(format: "userID == %@", userID),
                sortDescriptors: [NSSortDescriptor(key: "timestamp", ascending: false)],
                limit: 200,
                cursor: cursor
            )
            for record in page.records {
                guard let payload = ActivityItem(from: record)?.payload,
                      let id = payload.drinkEntryID, let ref = payload.photoURL else { continue }
                refs[id] = ref
            }
            cursor = page.cursor
        } while cursor != nil
        allPhotoRefs = refs
        return refs[entryID]
    }

    private func postedPhotoRef(entryID: String, userID: String) async throws -> String? {
        do {
            let records = try await cloudKitManager.fetchFromPublic(
                recordType: ActivityItem.recordType,
                predicate: NSPredicate(format: "entryID == %@ AND userID == %@", entryID, userID),
                limit: 5
            )
            return records.compactMap({ ActivityItem(from: $0)?.payload.photoURL }).first
        } catch let error as CKError where error.code == .invalidArguments {
            // entryID isn't indexed in this environment: reading all posts still finds it.
            return nil
        }
    }

    private func postActivity(_ activity: ActivityItem, photo: UIImage? = nil) async {
        #if DEBUG
        // Marketing captures: the demo person's badges never reach the feed or CloudKit.
        if UserDefaults.standard.bool(forKey: "screenshotDemo") { return }
        #endif
        AppLogger.activity.debug("Posting activity: \(activity.type.rawValue) by \(activity.displayName) visibility: \(activity.visibility.rawValue)")

        // Add to local list immediately
        activities.insert(activity, at: 0)

        // Friends on Android read posts from Supabase.
        #if DEBUG
        if !UserDefaults.standard.bool(forKey: "screenshotDemo") { SocialBridge.shared.mirror(activity, photo: photo) }
        #else
        SocialBridge.shared.mirror(activity, photo: photo)
        #endif

        do {
            let record = activity.toCKRecord()
            if activity.visibility == .onlyMe {
                try await cloudKitManager.saveToPrivate(record)
                AppLogger.activity.info("Private activity saved to private DB")
            } else {
                try await cloudKitManager.saveToPublic(record)
                AppLogger.activity.info("Activity posted to public DB")
            }
        } catch {
            AppLogger.activity.error("Failed to save activity: \(error.localizedDescription)")
        }

        // Notify global feed if this is a global photo
        if activity.isGlobalPhoto {
            globalPhotoPosted.send(activity)
        }
    }

    // MARK: - Cheers (Reactions)

    /// Tap on the reaction button: 🎉 if you haven't reacted, otherwise takes your reaction back.
    func toggleCheers(for activity: ActivityItem) async {
        await setReaction(myReaction(on: activity) == nil ? .cheers : nil, on: activity)
    }

    /// Your reaction on a post, from the live copy when there is one.
    func myReaction(on activity: ActivityItem) -> Reaction? {
        guard let currentID = currentUserID else { return nil }
        let live = activities.first(where: { $0.id == activity.id }) ?? activity
        return live.reactions[currentID]
    }

    /// Sets your reaction (nil removes it). Writes `cheersUserIDs` too, so older app
    /// versions still see the reaction, as a 🎉.
    func setReaction(_ reaction: Reaction?, on activity: ActivityItem) async {
        guard let currentID = currentUserID else { return }
        let live = activities.first(where: { $0.id == activity.id }) ?? activity
        let reactedAt = Date()
        let updated = ActivityItem.applying(reaction, by: currentID, cheers: live.cheersUserIDs, entries: live.reactionEntries, at: reactedAt)

        if let index = activities.firstIndex(where: { $0.id == activity.id }) {
            activities[index].cheersUserIDs = updated.cheers
            activities[index].cheersCount = updated.cheers.count
            activities[index].reactionEntries = updated.entries
        }
        // Notify so GlobalFeedService can update too
        cheersUpdated.send((activity.id, updated.cheers.count, updated.cheers, updated.entries))
        #if DEBUG
        if FakeGlobalFeed.isFake(userID: activity.userID) { return }
        #endif
        if reaction != nil { TelemetryService.reactionSent(reaction!.rawValue, isGlobal: activity.isGlobalPhoto) }

        // A friend on Android: the post and its reactions live in Supabase.
        if SocialBridge.shared.isBridged(userID: activity.userID) {
            await SocialBridge.shared.setReaction(activityID: activity.id, reaction: reaction)
            return
        }

        do {
            let predicate = NSPredicate(format: "activityID == %@", activity.id.uuidString)
            let records = try await cloudKitManager.fetchFromPublic(
                recordType: ActivityItem.recordType,
                predicate: predicate,
                limit: 1
            )
            guard let existingRecord = records.first else { return }
            func apply(to record: CKRecord) {
                let next = ActivityItem.applying(
                    reaction, by: currentID,
                    cheers: record["cheersUserIDs"] as? [String] ?? [],
                    entries: record["reactions"] as? [String],
                    at: reactedAt
                )
                record["cheersUserIDs"] = next.cheers.isEmpty ? nil : next.cheers
                record["cheersCount"] = next.cheers.count
                record["reactions"] = next.entries.isEmpty ? nil : next.entries
            }
            apply(to: existingRecord)
            // On a conflict, re-apply on top of the server's current state.
            try await cloudKitManager.saveToPublicWithConflictResolution(existingRecord) { serverRecord, _ in
                apply(to: serverRecord)
            }
        } catch {
            AppLogger.activity.error("Failed to update reaction: \(error.localizedDescription)")
        }
    }

    func hasUserCheered(_ activity: ActivityItem) -> Bool {
        guard let currentID = currentUserID else { return false }
        // Check the live list first (friends feed), then fall back to passed-in item
        if let liveItem = activities.first(where: { $0.id == activity.id }) {
            return liveItem.cheersUserIDs.contains(currentID)
        }
        return activity.cheersUserIDs.contains(currentID)
    }

    // MARK: - Content Reports

    func submitReport(activityID: String, reportedUserID: String, reporterUserID: String, reason: ContentReport.ReportReason, details: String?) async {
        #if DEBUG
        if FakeGlobalFeed.isFake(userID: reportedUserID) { return }
        #endif
        if SocialBridge.shared.isBridged(userID: reportedUserID), let id = UUID(uuidString: activityID) {
            await SocialBridge.shared.report(activityID: id, reportedUserID: reportedUserID, reason: reason.rawValue, details: details)
            return
        }
        // An iPhone person's Global photo may also be on Android's feed: hide that copy too.
        if let id = UUID(uuidString: activityID) {
            Task { await SocialBridge.shared.reportMirrored(activityID: id, reason: reason.rawValue, details: details) }
        }
        let report = ContentReport(
            reportedActivityID: activityID,
            reportedUserID: reportedUserID,
            reporterUserID: reporterUserID,
            reason: reason,
            details: details
        )

        do {
            let record = report.toCKRecord()
            try await cloudKitManager.saveToPublic(record)
            AppLogger.activity.info("Content report submitted for activity: \(activityID)")

            // Auto-hide: set isGlobalPhoto = 0 so it disappears from everyone's Global feed
            let predicate = NSPredicate(format: "activityID == %@", activityID)
            let records = try await cloudKitManager.fetchFromPublic(
                recordType: ActivityItem.recordType,
                predicate: predicate,
                limit: 1
            )
            if let activityRecord = records.first {
                activityRecord["isGlobalPhoto"] = 0
                try await cloudKitManager.saveToPublic(activityRecord)
                AppLogger.activity.info("Reported activity hidden from global feed: \(activityID)")
            }
        } catch {
            AppLogger.activity.error("Failed to submit report: \(error.localizedDescription)")
        }
    }

    // MARK: - Sharing Preferences

    func updatePreferences(_ preferences: UserSharingPreferences) {
        sharingPreferences = preferences
        savePreferences()
    }

    private func savePreferences() {
        do {
            let data = try JSONEncoder().encode(sharingPreferences)
            UserDefaults.standard.set(data, forKey: preferencesKey)
        } catch {
            AppLogger.activity.error("Failed to save sharing preferences: \(error.localizedDescription)")
        }
    }

    private static func loadPreferences() -> UserSharingPreferences {
        guard let data = UserDefaults.standard.data(forKey: "UserSharingPreferences") else {
            return .default
        }

        do {
            var prefs = try JSONDecoder().decode(UserSharingPreferences.self, from: data)
            // Global used to be opt-in and off by default, so a saved `false`
            // almost always means "never touched it". Move everyone to the new
            // default once; the "Post to" line shows Global before every post.
            let migrationKey = "didAdoptGlobalPhotoDefault"
            if !UserDefaults.standard.bool(forKey: migrationKey) {
                prefs.sharePhotosGlobally = true
                UserDefaults.standard.set(true, forKey: migrationKey)
                if let migrated = try? JSONEncoder().encode(prefs) {
                    UserDefaults.standard.set(migrated, forKey: "UserSharingPreferences")
                }
            }
            return prefs
        } catch {
            return .default
        }
    }

    // MARK: - Debug

    #if DEBUG
    @Published var isUsingFakeData = false

    func addTestActivities() {
        isUsingFakeData = true
        activities = [
            // Badge unlocks
            ActivityItem(
                userID: "test1",
                displayName: "DCFan",
                type: .badgeUnlock,
                timestamp: Date().addingTimeInterval(-1800),
                payload: ActivityPayload(badgeID: "centurion", badgeTitle: "Centurion", badgeIcon: "shield.fill", badgeRarity: .rare),
                cheersCount: 15,
                cheersUserIDs: ["test2", "test3"]
            ),
            ActivityItem(
                userID: "test4",
                displayName: "SodaQueen",
                type: .badgeUnlock,
                timestamp: Date().addingTimeInterval(-5400),
                payload: ActivityPayload(badgeID: "legend", badgeTitle: "Legendary Status", badgeIcon: "crown.fill", badgeRarity: .legendary),
                cheersCount: 42,
                cheersUserIDs: ["test1", "test2", "test3", "test5"]
            ),
            // Streak milestones
            ActivityItem(
                userID: "test2",
                displayName: "CokeZeroKing",
                type: .streakMilestone,
                timestamp: Date().addingTimeInterval(-3600),
                payload: ActivityPayload(streakDays: 100, streakMessage: "Century club!"),
                cheersCount: 28,
                cheersUserIDs: []
            ),
            ActivityItem(
                userID: "test5",
                displayName: "BubbleMaster",
                type: .streakMilestone,
                timestamp: Date().addingTimeInterval(-14400),
                payload: ActivityPayload(streakDays: 7, streakMessage: "One week strong!"),
                cheersCount: 8,
                cheersUserIDs: []
            ),
            // Drink logs
            ActivityItem(
                userID: "test3",
                displayName: "FountainFinder",
                type: .drinkLog,
                timestamp: Date().addingTimeInterval(-7200),
                payload: ActivityPayload(drinkType: .mcdonaldsLarge, drinkNote: "Perfect fountain ratio!", hasPhoto: true),
                cheersCount: 6,
                cheersUserIDs: []
            ),
            ActivityItem(
                userID: "test1",
                displayName: "DCFan",
                type: .drinkLog,
                timestamp: Date().addingTimeInterval(-10800),
                payload: ActivityPayload(drinkType: .regularCan, drinkNote: nil, hasPhoto: false),
                cheersCount: 2,
                cheersUserIDs: []
            ),
            ActivityItem(
                userID: "test4",
                displayName: "SodaQueen",
                type: .drinkLog,
                timestamp: Date().addingTimeInterval(-18000),
                payload: ActivityPayload(drinkType: .chickfilaLarge, drinkNote: "Chick-fil-A hits different", hasPhoto: true),
                cheersCount: 11,
                cheersUserIDs: []
            ),
            // More badge unlocks
            ActivityItem(
                userID: "test3",
                displayName: "FountainFinder",
                type: .badgeUnlock,
                timestamp: Date().addingTimeInterval(-21600),
                payload: ActivityPayload(badgeID: "explorer", badgeTitle: "Explorer", badgeIcon: "map.fill", badgeRarity: .uncommon),
                cheersCount: 4,
                cheersUserIDs: []
            ),
            ActivityItem(
                userID: "test2",
                displayName: "CokeZeroKing",
                type: .badgeUnlock,
                timestamp: Date().addingTimeInterval(-43200),
                payload: ActivityPayload(badgeID: "marathon", badgeTitle: "Marathon Sipper", badgeIcon: "figure.run", badgeRarity: .epic),
                cheersCount: 19,
                cheersUserIDs: []
            ),
        ] + myTestPosts()
    }

    /// Your own posts with reactions on them, so the notifications bell has something to show.
    private func myTestPosts() -> [ActivityItem] {
        guard let me = currentUserID else { return [] }
        func post(hoursAgo: Double, type: ActivityType, payload: ActivityPayload, global: Bool, reactions: [(String, Reaction, Double)]) -> ActivityItem {
            var item = ActivityItem(
                userID: me, displayName: "You", type: type,
                timestamp: Date().addingTimeInterval(-hoursAgo * 3600), payload: payload,
                isGlobalPhoto: global, visibility: global ? .public : .friends
            )
            for (user, reaction, minutesAgo) in reactions {
                let next = ActivityItem.applying(reaction, by: user, cheers: item.cheersUserIDs, entries: item.reactionEntries,
                                                 at: Date().addingTimeInterval(-minutesAgo * 60))
                item.cheersUserIDs = next.cheers
                item.reactionEntries = next.entries
            }
            item.cheersCount = item.cheersUserIDs.count
            return item
        }
        return [
            post(hoursAgo: 5, type: .drinkLog,
                 payload: .forDrink(type: .bottle20oz, note: "first sip of the day", hasPhoto: true, photoURL: FakeGlobalFeed.photoPrefix + "0"),
                 global: true, reactions: [("test3", .love, 200), ("test1", .fire, 95), ("test2", .cheers, 3)]),
            post(hoursAgo: 30, type: .drinkLog,
                 payload: .forDrink(type: .mcdonaldsLarge, note: nil, hasPhoto: true, photoURL: FakeGlobalFeed.photoPrefix + "2"),
                 global: true, reactions: [("test5", .lol, 1500)]),
            post(hoursAgo: 80, type: .streakMilestone, payload: .forStreak(30),
                 global: false, reactions: [("test4", .cheers, 4300)]),
        ]
    }

    func clearTestActivities() {
        activities = []
        isUsingFakeData = false
    }
    #endif

    // MARK: - Data Management

    /// Clear all local activity data (used for account deletion)
    func clearAllData() {
        activities = []
        #if DEBUG
        isUsingFakeData = false
        #endif
    }
}
