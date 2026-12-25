import Foundation
import CloudKit
import os

@MainActor
class FriendConnectionService: ObservableObject {
    @Published var friends: [UserProfile] = []
    @Published var pendingRequests: [FriendConnection] = []
    @Published var sentRequests: [FriendConnection] = []
    @Published var isLoading = false
    @Published var error: FriendError?

    enum FriendError: Error, LocalizedError {
        case notFound
        case alreadyFriends
        case alreadyRequested
        case cannotAddSelf
        case fetchFailed(Error)
        case saveFailed(Error)

        var errorDescription: String? {
            switch self {
            case .notFound:
                return "User not found"
            case .alreadyFriends:
                return "You're already friends"
            case .alreadyRequested:
                return "Friend request already sent"
            case .cannotAddSelf:
                return "You can't add yourself"
            case .fetchFailed(let error):
                return "Failed to load: \(error.localizedDescription)"
            case .saveFailed(let error):
                return "Failed to save: \(error.localizedDescription)"
            }
        }
    }

    private let cloudKitManager: CloudKitManager
    private var connectionRecordIDs: [UUID: CKRecord.ID] = [:]
    /// Maps friend userID to the CKRecord.ID of the connection (for removal)
    private var friendConnectionRecordIDs: [String: CKRecord.ID] = [:]

    var friendIDs: Set<String> {
        Set(friends.map { $0.userIDString })
    }

    init(cloudKitManager: CloudKitManager) {
        self.cloudKitManager = cloudKitManager
    }

    // MARK: - Load Data

    private var isCurrentlyLoading = false
    private var lastLoadDate: Date?
    private var lastLoadUserID: String?
    private let freshnessWindow: TimeInterval = 30

    func loadFriends(forUserID userID: String, force: Bool = false) async {
        // Unstructured, so a pull-to-refresh that SwiftUI cancels mid-way (it does
        // when the view updates) can't cancel the CloudKit and Supabase requests.
        await Task { await performLoad(forUserID: userID, force: force) }.value
    }

    private func performLoad(forUserID userID: String, force: Bool) async {
        // Freshness gate
        if !force, let lastID = lastLoadUserID, lastID == userID,
           let lastDate = lastLoadDate,
           Date().timeIntervalSince(lastDate) < freshnessWindow {
            return
        }

        #if DEBUG
        // Marketing captures use made-up friends; a real load would replace them.
        if UserDefaults.standard.bool(forKey: "screenshotDemo") { return }
        #endif

        // Prevent redundant concurrent loads
        guard !isCurrentlyLoading else { return }
        isCurrentlyLoading = true
        isLoading = true
        defer {
            isLoading = false
            isCurrentlyLoading = false
        }

        AppLogger.friends.debug("Loading friends for userID: \(userID)")

        do {
            // Fetch accepted connections
            let connectionRecords = try await cloudKitManager.fetchFriendConnections(forUserID: userID)
            AppLogger.friends.debug("Fetched \(connectionRecords.count) accepted connections")
            var connections: [FriendConnection] = []

            // Clear previous mappings
            friendConnectionRecordIDs.removeAll()

            for record in connectionRecords {
                if let connection = FriendConnection(from: record) {
                    connections.append(connection)
                    connectionRecordIDs[connection.id] = record.recordID
                    // Store mapping from friend's userID to record ID for easy removal
                    let friendUserID = connection.otherUserID(currentUserID: userID)
                    friendConnectionRecordIDs[friendUserID] = record.recordID
                }
            }

            // Get friend user IDs
            let friendUserIDs = connections.map { $0.otherUserID(currentUserID: userID) }

            // Fetch friend profiles in parallel with pending + sent request queries
            let ckManager = cloudKitManager
            async let loadedFriendsTask: [UserProfile] = withTaskGroup(of: UserProfile?.self) { group in
                for friendID in friendUserIDs {
                    group.addTask {
                        do {
                            if let record = try await ckManager.fetchUserProfile(byUserID: friendID) {
                                return UserProfile(from: record)
                            }
                        } catch {
                            AppLogger.friends.error("Failed to fetch profile for \(friendID): \(error.localizedDescription)")
                        }
                        return nil
                    }
                }
                var results: [UserProfile] = []
                for await profile in group {
                    if let profile = profile {
                        results.append(profile)
                    }
                }
                return results
            }
            async let pendingRecordsTask = cloudKitManager.fetchPendingRequests(forUserID: userID)
            async let sentRecordsTask = cloudKitManager.fetchSentRequests(forUserID: userID)

            let loadedFriends = await loadedFriendsTask
            let pendingRecords = try await pendingRecordsTask
            let sentRecords = try await sentRecordsTask
            let bridged = await loadBridged(userID: userID)

            friends = Self.merge(loadedFriends, bridged.friends)

            // Pending requests (requests TO this user)
            AppLogger.friends.debug("Fetched \(pendingRecords.count) pending requests (to this user)")
            pendingRequests = pendingRecords.compactMap { record in
                if let connection = FriendConnection(from: record) {
                    connectionRecordIDs[connection.id] = record.recordID
                    AppLogger.friends.debug("Pending request from: \(connection.requesterID) to: \(connection.targetID)")
                    return connection
                } else {
                    // Log why parsing failed
                    AppLogger.friends.error("Failed to parse FriendConnection record!")
                    AppLogger.friends.error("  connectionID: \(record["connectionID"] as? String ?? "MISSING")")
                    AppLogger.friends.error("  requesterID: \(record["requesterID"] as? String ?? "MISSING")")
                    AppLogger.friends.error("  targetID: \(record["targetID"] as? String ?? "MISSING")")
                    AppLogger.friends.error("  status: \(record["status"] as? String ?? "MISSING")")
                    AppLogger.friends.error("  createdAt: \(record["createdAt"] as? Date ?? Date.distantPast)")
                    AppLogger.friends.error("  All keys: \(record.allKeys())")
                }
                return nil
            }

            // Sent requests (requests FROM this user)
            AppLogger.friends.debug("Fetched \(sentRecords.count) sent requests (from this user)")
            sentRequests = sentRecords.compactMap { record in
                if let connection = FriendConnection(from: record) {
                    connectionRecordIDs[connection.id] = record.recordID
                    return connection
                }
                return nil
            }
            pendingRequests += bridged.incoming
            sentRequests += bridged.sent

            AppLogger.friends.info("Load complete - Friends: \(self.friends.count), Pending: \(self.pendingRequests.count), Sent: \(self.sentRequests.count)")

            lastLoadDate = Date()
            lastLoadUserID = userID
            self.error = nil
        } catch {
            AppLogger.friends.error("Loading friends failed: \(error.localizedDescription)")
            // A cancelled request isn't a failure worth showing; the next load will run.
            let cancelled = error is CancellationError || (error as? CKError)?.code == .operationCancelled
            if !cancelled { self.error = .fetchFailed(error) }
            // iCloud trouble shouldn't hide friends on Android.
            let bridged = await loadBridged(userID: userID)
            friends = Self.merge(friends.filter { !bridge.isBridged(userID: $0.userIDString) }, bridged.friends)
            pendingRequests = pendingRequests.filter { !bridge.isBridged(connection: $0) } + bridged.incoming
            sentRequests = sentRequests.filter { !bridge.isBridged(connection: $0) } + bridged.sent
        }
    }

    // MARK: - Android friends (Supabase bridge)

    private var bridge: SocialBridge { .shared }

    private func loadBridged(userID: String) async -> SocialBridge.Snapshot {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "screenshotDemo") { return .init() }
        #endif
        bridge.legacyUserID = userID
        return await bridge.load()
    }

    /// CloudKit friends plus Android friends, without doubles.
    private static func merge(_ cloudKit: [UserProfile], _ bridged: [UserProfile]) -> [UserProfile] {
        let codes = Set(cloudKit.map(\.friendCode))
        return (cloudKit + bridged.filter { !codes.contains($0.friendCode) })
            .sorted { $0.displayName < $1.displayName }
    }

    /// True for someone on Android (their friendship lives in Supabase).
    func isOnAndroid(_ userID: String) -> Bool { bridge.isBridged(userID: userID) }

    // MARK: - Friend Code Lookup

    func lookupUserByFriendCode(_ code: String) async throws -> UserProfile? {
        AppLogger.friends.debug("Looking up user by friend code: \(code)")
        let record: CKRecord?
        do {
            record = try await cloudKitManager.fetchUserProfile(byFriendCode: code)
        } catch {
            // No iCloud: the code may still belong to someone on Android.
            if let android = await bridge.lookup(friendCode: code) { return android }
            throw error
        }
        guard let record else {
            // Not on iPhone; try Android.
            if let android = await bridge.lookup(friendCode: code) {
                AppLogger.friends.info("Found Android user: \(android.displayName)")
                return android
            }
            AppLogger.friends.debug("No user found for friend code: \(code)")
            return nil
        }
        if let profile = UserProfile(from: record) {
            AppLogger.friends.info("Found user: \(profile.displayName), userID: \(profile.userIDString), friendCode: \(profile.friendCode)")
            return profile
        }
        AppLogger.friends.error("Failed to parse profile from record")
        return nil
    }

    // MARK: - User ID Lookup

    func lookupUserByID(_ userID: String) async throws -> UserProfile? {
        AppLogger.friends.debug("Looking up user by ID: \(userID)")
        #if DEBUG
        // Check for fake profiles first during testing
        if let fakeProfile = lookupFakeRequester(userID: userID) {
            AppLogger.friends.debug("Found fake profile for: \(userID)")
            return fakeProfile
        }
        #endif

        if let android = bridge.profiles[userID] { return android }
        if let globalAuthor = await bridge.globalAuthorProfile(userID) { return globalAuthor }

        guard let record = try await cloudKitManager.fetchUserProfile(byUserID: userID) else {
            AppLogger.friends.debug("No profile found for userID: \(userID)")
            return nil
        }
        if let profile = UserProfile(from: record) {
            AppLogger.friends.info("Found profile: \(profile.displayName) for userID: \(userID)")
            return profile
        }
        AppLogger.friends.error("Failed to parse profile record for userID: \(userID)")
        return nil
    }

    // MARK: - Username Search

    func searchByUsername(_ query: String) async throws -> [UserProfile] {
        let records = try await cloudKitManager.searchUserProfiles(byUsername: query)
        return records.compactMap { UserProfile(from: $0) }
    }

    // MARK: - Send Friend Request

    func sendFriendRequest(from currentUserID: String, to targetProfile: UserProfile) async throws {
        AppLogger.friends.debug("=== SENDING FRIEND REQUEST ===")
        AppLogger.friends.debug("From (requesterID): \(currentUserID)")
        AppLogger.friends.debug("To (targetID): \(targetProfile.userIDString)")
        AppLogger.friends.debug("Target displayName: \(targetProfile.displayName)")
        AppLogger.friends.debug("Target friendCode: \(targetProfile.friendCode)")

        // Check if trying to add self
        guard targetProfile.userIDString != currentUserID else {
            AppLogger.friends.error("Cannot add self")
            throw FriendError.cannotAddSelf
        }

        // Check if already friends
        if friends.contains(where: { $0.userIDString == targetProfile.userIDString }) {
            AppLogger.friends.error("Already friends")
            throw FriendError.alreadyFriends
        }

        // Check if already sent a request
        if sentRequests.contains(where: { $0.targetID == targetProfile.userIDString }) {
            AppLogger.friends.error("Already sent a request")
            throw FriendError.alreadyRequested
        }

        // Check if they already sent us a request (auto-accept)
        if let pendingRequest = pendingRequests.first(where: { $0.requesterID == targetProfile.userIDString }) {
            AppLogger.friends.info("They already sent us a request - auto-accepting")
            try await acceptRequest(pendingRequest, currentUserID: currentUserID)
            return
        }

        if bridge.isBridged(userID: targetProfile.userIDString) {
            try await bridge.sendRequest(to: targetProfile)
            TelemetryService.friendRequestSent()
            await loadFriends(forUserID: currentUserID, force: true)
            return
        }

        // Create new friend request
        let connection = FriendConnection(
            requesterID: currentUserID,
            targetID: targetProfile.userIDString
        )

        AppLogger.friends.debug("Saving FriendConnection to CloudKit...")
        let record = connection.toCKRecord()
        try await cloudKitManager.saveToPublic(record)
        AppLogger.friends.info("FriendConnection saved successfully! RecordID: \(record.recordID)")
        connectionRecordIDs[connection.id] = record.recordID
        sentRequests.append(connection)
        AppLogger.friends.info("=== FRIEND REQUEST SENT SUCCESSFULLY ===")
        TelemetryService.friendRequestSent()
    }

    // MARK: - Accept Request

    func acceptRequest(_ connection: FriendConnection, currentUserID: String) async throws {
        AppLogger.friends.debug("acceptRequest for connection.id: \(connection.id)")
        AppLogger.friends.debug("connectionRecordIDs keys: \(self.connectionRecordIDs.keys)")

        if bridge.isBridged(connection: connection) {
            try await bridge.accept(connection)
            pendingRequests.removeAll { $0.id == connection.id }
            TelemetryService.friendRequestAccepted()
            await loadFriends(forUserID: currentUserID, force: true)
            return
        }

        var updated = connection
        updated.status = .accepted
        updated.acceptedAt = Date()

        guard let recordID = connectionRecordIDs[connection.id] else {
            AppLogger.friends.error("No recordID found for connection.id: \(connection.id)")
            throw FriendError.saveFailed(NSError(domain: "FriendService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Record ID not found"]))
        }
        AppLogger.friends.debug("Found recordID: \(recordID)")

        let record = updated.toCKRecord(existingRecordID: recordID)
        try await cloudKitManager.saveToPublic(record)

        // Remove from pending and add friend
        pendingRequests.removeAll { $0.id == connection.id }
        TelemetryService.friendRequestAccepted()

        // Fetch the requester's profile
        if let requesterRecord = try await cloudKitManager.fetchUserProfile(byUserID: connection.requesterID),
           let requesterProfile = UserProfile(from: requesterRecord) {
            friends.append(requesterProfile)
            friends.sort { $0.displayName < $1.displayName }
        }
    }

    // MARK: - Decline/Remove

    func declineRequest(_ connection: FriendConnection) async throws {
        AppLogger.friends.debug("declineRequest for connection.id: \(connection.id)")
        if bridge.isBridged(connection: connection) {
            try await bridge.remove(connectionID: connection.id)
            pendingRequests.removeAll { $0.id == connection.id }
            sentRequests.removeAll { $0.id == connection.id }
            return
        }

        guard let recordID = connectionRecordIDs[connection.id] else {
            AppLogger.friends.error("No recordID found for connection.id: \(connection.id)")
            throw FriendError.saveFailed(NSError(domain: "FriendService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Record ID not found for decline"]))
        }
        AppLogger.friends.debug("Found recordID: \(recordID), deleting...")

        try await cloudKitManager.deleteFromPublic(recordID: recordID)
        pendingRequests.removeAll { $0.id == connection.id }
        connectionRecordIDs.removeValue(forKey: connection.id)
        AppLogger.friends.info("Decline completed successfully")
    }

    func removeFriend(_ profile: UserProfile, currentUserID: String) async throws {
        AppLogger.friends.debug("Removing friend: \(profile.displayName) (userID: \(profile.userIDString))")

        if friendConnectionRecordIDs[profile.userIDString] == nil, bridge.isBridged(userID: profile.userIDString) {
            try await bridge.removeFriend(userID: profile.userIDString)
            friends.removeAll { $0.id == profile.id }
            return
        }

        // Find the connection record ID using the friend's userID
        guard let recordID = friendConnectionRecordIDs[profile.userIDString] else {
            AppLogger.friends.error("No connection record found for userID: \(profile.userIDString)")
            AppLogger.friends.error("Available mappings: \(self.friendConnectionRecordIDs.keys.joined(separator: ", "))")
            throw FriendError.notFound
        }

        AppLogger.friends.debug("Found connection recordID: \(recordID.recordName), deleting...")

        try await cloudKitManager.deleteFromPublic(recordID: recordID)

        // Update local state
        friends.removeAll { $0.id == profile.id }
        friendConnectionRecordIDs.removeValue(forKey: profile.userIDString)

        AppLogger.friends.info("Friend removed successfully")
    }

    // MARK: - Block / Unblock

    func blockUser(blockerID: String, targetID: String) async throws {
        #if DEBUG
        if FakeGlobalFeed.isFake(userID: targetID) { return }
        #endif
        AppLogger.friends.debug("Blocking user: \(targetID)")
        if bridge.isBridged(userID: targetID) {
            try await bridge.block(userID: targetID)
            friends.removeAll { $0.userIDString == targetID }
            pendingRequests.removeAll { $0.requesterID == targetID }
            return
        }

        let connection = FriendConnection(
            requesterID: blockerID,
            targetID: targetID,
            status: .blocked,
            createdAt: Date()
        )

        let record = connection.toCKRecord()
        try await cloudKitManager.saveToPublic(record)

        // Remove from friends if they were a friend
        friends.removeAll { $0.userIDString == targetID }
        friendConnectionRecordIDs.removeValue(forKey: targetID)

        AppLogger.friends.info("User blocked: \(targetID)")
    }

    func unblockUser(blockerID: String, targetID: String) async throws {
        AppLogger.friends.debug("Unblocking user: \(targetID)")
        if bridge.blockedUserIDs.contains(targetID) {
            try await bridge.unblock(userID: targetID)
            return
        }

        // Find the block record
        let predicate = NSPredicate(format: "requesterID == %@ AND targetID == %@ AND status == %@", blockerID, targetID, "blocked")
        let records = try await cloudKitManager.fetchFromPublic(recordType: FriendConnection.recordType, predicate: predicate, limit: 1)

        if let record = records.first {
            try await cloudKitManager.deleteFromPublic(recordID: record.recordID)
            AppLogger.friends.info("User unblocked: \(targetID)")
        }
    }

    func fetchBlockedUserIDs(forUserID userID: String) async throws -> Set<String> {
        #if DEBUG
        // Marketing captures: no waiting on CloudKit before the demo feed shows.
        if UserDefaults.standard.bool(forKey: "screenshotDemo") { return [] }
        #endif
        let predicate = NSPredicate(format: "requesterID == %@ AND status == %@", userID, "blocked")
        do {
            let records = try await cloudKitManager.fetchFromPublic(recordType: FriendConnection.recordType, predicate: predicate)
            let blockedIDs = records.compactMap { $0["targetID"] as? String }
            return Set(blockedIDs).union(bridge.blockedUserIDs)
        } catch let error as CKError where error.code == .unknownItem {
            return bridge.blockedUserIDs
        }
    }

    func fetchBlockedUsers(forUserID userID: String) async throws -> [BlockedUser] {
        let predicate = NSPredicate(format: "requesterID == %@ AND status == %@", userID, "blocked")
        do {
            let records = try await cloudKitManager.fetchFromPublic(recordType: FriendConnection.recordType, predicate: predicate)
            var blockedUsers: [BlockedUser] = []
            for record in records {
                guard let targetID = record["targetID"] as? String else { continue }
                let displayName: String
                if let profileRecord = try await cloudKitManager.fetchUserProfile(byUserID: targetID),
                   let profile = UserProfile(from: profileRecord) {
                    displayName = profile.displayName
                } else {
                    displayName = "Unknown User"
                }
                blockedUsers.append(BlockedUser(userID: targetID, displayName: displayName, recordID: record.recordID))
            }
            return blockedUsers + bridge.blockedUsers
        } catch let error as CKError where error.code == .unknownItem {
            return bridge.blockedUsers
        }
    }

    // MARK: - Leaderboard

    func fetchLeaderboard(category: LeaderboardCategory, scope: LeaderboardScope, currentUserID: String?) async throws -> [LeaderboardEntry] {
        let records: [CKRecord]

        switch scope {
        case .friends:
            var ids = Array(friendIDs)
            if let currentUserID = currentUserID {
                ids.append(currentUserID)
            }
            records = try await cloudKitManager.fetchLeaderboard(
                category: category.sortKey,
                friendsOnly: true,
                friendIDs: ids
            )
        case .global:
            records = try await cloudKitManager.fetchLeaderboard(
                category: category.sortKey,
                friendsOnly: false,
                friendIDs: []
            )
        }

        var profiles = records.compactMap { UserProfile(from: $0) }
        switch scope {
        case .friends:
            // Android friends aren't in CloudKit; their numbers come from Supabase.
            profiles += friends.filter { bridge.isBridged(userID: $0.userIDString) }
        case .global:
            #if DEBUG
            let demo = UserDefaults.standard.bool(forKey: "screenshotDemo")
            #else
            let demo = false
            #endif
            if !demo { profiles += await bridge.globalLeaderboard(sortKey: category.sortKey) }
        }
        var sorted = profiles.sorted { category.value(from: $0) > category.value(from: $1) }
        if scope == .global { sorted = Array(sorted.prefix(100)) }

        return sorted.enumerated().map { index, profile in
            LeaderboardEntry(
                from: profile,
                rank: index + 1,
                category: category,
                currentUserID: currentUserID,
                friendIDs: friendIDs
            )
        }
    }

    // MARK: - Debug

    #if DEBUG
    @Published var isUsingFakeData = false

    /// Stores fake requester profiles for lookup during testing
    private var fakeRequesterProfiles: [String: UserProfile] = [:]

    func addFakeFriends() {
        let fakeFriends: [UserProfile] = [
            createFakeProfile(name: "DCFan", username: "dcfan99", streak: 45, weekly: 28, monthly: 112, allTime: 1847),
            createFakeProfile(name: "CokeZeroKing", username: "cokezeroking", streak: 180, weekly: 35, monthly: 140, allTime: 4521),
            createFakeProfile(name: "FountainFinder", username: "fountainfinder", streak: 12, weekly: 21, monthly: 84, allTime: 892),
            createFakeProfile(name: "SodaQueen", username: "sodaqueen", streak: 67, weekly: 42, monthly: 168, allTime: 2156),
            createFakeProfile(name: "BubbleMaster", username: "bubblemaster", streak: 7, weekly: 14, monthly: 56, allTime: 423),
        ]
        friends = fakeFriends
        isUsingFakeData = true
    }

    func clearFakeFriends() {
        friends = []
        isUsingFakeData = false
    }

    /// Simulates receiving friend requests from fake users
    func addFakePendingRequests(targetUserID: String) {
        let fakeRequesters: [(name: String, username: String)] = [
            ("CaffeineCraver", "caffeinecraver"),
            ("DietDrinker42", "dietdrinker42"),
            ("SipMaster", "sipmaster"),
        ]

        var newRequests: [FriendConnection] = []

        for requester in fakeRequesters {
            let profile = createFakeProfile(
                name: requester.name,
                username: requester.username,
                streak: Int.random(in: 5...100),
                weekly: Int.random(in: 10...50),
                monthly: Int.random(in: 40...200),
                allTime: Int.random(in: 500...3000)
            )

            // Store profile for lookup
            fakeRequesterProfiles[profile.userIDString] = profile

            // Create pending request
            let request = FriendConnection(
                requesterID: profile.userIDString,
                targetID: targetUserID,
                status: .pending,
                createdAt: Date().addingTimeInterval(-Double.random(in: 60...3600))
            )
            newRequests.append(request)
        }

        pendingRequests = newRequests
        isUsingFakeData = true
    }

    func clearFakePendingRequests() {
        pendingRequests = []
        fakeRequesterProfiles = [:]
    }

    /// Override lookup to return fake profiles during testing
    func lookupFakeRequester(userID: String) -> UserProfile? {
        return fakeRequesterProfiles[userID]
    }

    /// Returns fake leaderboard entries from local friends data + current user
    func getFakeLeaderboard(category: LeaderboardCategory, currentUserID: String?, currentUserProfile: UserProfile?) -> [LeaderboardEntry] {
        // Combine fake friends with current user
        var allProfiles = friends
        if let currentProfile = currentUserProfile {
            allProfiles.append(currentProfile)
        }

        let sorted = allProfiles.sorted { category.value(from: $0) > category.value(from: $1) }
        return sorted.enumerated().map { index, profile in
            LeaderboardEntry(
                from: profile,
                rank: index + 1,
                category: category,
                currentUserID: currentUserID,
                friendIDs: friendIDs
            )
        }
    }

    private func createFakeProfile(name: String, username: String, streak: Int, weekly: Int, monthly: Int, allTime: Int) -> UserProfile {
        let identity = UserIdentity(
            id: UUID(),
            displayName: name,
            friendCode: String(format: "%06d", Int.random(in: 100000...999999)),
            username: username,
            createdAt: Date().addingTimeInterval(-Double.random(in: 86400...31536000))
        )
        var profile = UserProfile(from: identity)
        profile.currentStreak = streak
        profile.weeklyDrinks = weekly
        profile.weeklyOunces = Double(weekly) * 12.0
        profile.monthlyDrinks = monthly
        profile.monthlyOunces = Double(monthly) * 12.0
        profile.allTimeDrinks = allTime
        profile.allTimeOunces = Double(allTime) * 12.0
        return profile
    }
    #endif

    // MARK: - Data Management

    /// Clear all local friend data (used for account deletion)
    func clearAllData() {
        friends = []
        pendingRequests = []
        bridge.clear()
        InboxService.shared.clear()
        #if DEBUG
        fakeRequesterProfiles = [:]
        isUsingFakeData = false
        #endif
    }
}
