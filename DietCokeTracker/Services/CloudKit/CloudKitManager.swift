import Foundation
import CloudKit
import os

@MainActor
class CloudKitManager: ObservableObject {
    static let containerID = "iCloud.co.brevinb.fridgecig"

    private let container: CKContainer
    private let publicDatabase: CKDatabase
    private let privateDatabase: CKDatabase

    @Published var isAvailable = false
    @Published var accountStatus: CKAccountStatus = .couldNotDetermine

    init() {
        container = CKContainer(identifier: Self.containerID)
        publicDatabase = container.publicCloudDatabase
        privateDatabase = container.privateCloudDatabase
    }

    // MARK: - Account Status

    func checkAccountStatus() async {
        do {
            let status = try await container.accountStatus()
            accountStatus = status
            isAvailable = (status == .available)
        } catch {
            accountStatus = .couldNotDetermine
            isAvailable = false
        }
    }

    // MARK: - Private Database (User's own data)

    func saveToPrivate(_ record: CKRecord) async throws {
        let (saveResults, _) = try await privateDatabase.modifyRecords(
            saving: [record],
            deleting: [],
            savePolicy: .allKeys,
            atomically: false
        )

        for (_, result) in saveResults {
            if case .failure(let error) = result {
                throw error
            }
        }
    }

    func fetchFromPrivate(recordType: String, predicate: NSPredicate = NSPredicate(value: true)) async throws -> [CKRecord] {
        // Use a query with TRUEPREDICATE which doesn't require indexed fields
        let query = CKQuery(recordType: recordType, predicate: NSPredicate(value: true))
        // Sort by creation date to avoid needing queryable indexes
        query.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

        do {
            return try await fetchAllPagesFromPrivate(query)
        } catch let error as CKError where error.code == .unknownItem {
            // Schema doesn't exist yet
            return []
        } catch let error as CKError where error.code == .invalidArguments {
            // Query not supported - try fetching without query using record zone changes
            return try await fetchAllFromPrivateZone(recordType: recordType)
        }
    }

    /// CloudKit returns a query's records a page at a time: keep going until there are no more.
    private func fetchAllPagesFromPrivate(_ query: CKQuery, zoneID: CKRecordZone.ID? = nil) async throws -> [CKRecord] {
        var page = try await privateDatabase.records(matching: query, inZoneWith: zoneID)
        var records = page.matchResults.compactMap { try? $0.1.get() }
        while let cursor = page.queryCursor {
            page = try await privateDatabase.records(continuingMatchFrom: cursor)
            records += page.matchResults.compactMap { try? $0.1.get() }
        }
        return records
    }

    /// Fetch all records of a type from the default zone using zone changes
    private func fetchAllFromPrivateZone(recordType: String) async throws -> [CKRecord] {
        let zoneID = CKRecordZone.default().zoneID

        // Fetch all record IDs first, then fetch the records
        let query = CKQuery(recordType: recordType, predicate: NSPredicate(value: true))

        do {
            // Try a simpler query approach
            return try await fetchAllPagesFromPrivate(query, zoneID: zoneID)
        } catch {
            // If all else fails, return empty (schema may not exist)
            AppLogger.cloudKit.error("Failed to fetch from private zone: \(error.localizedDescription)")
            return []
        }
    }

    func deleteFromPrivate(recordID: CKRecord.ID) async throws {
        try await privateDatabase.deleteRecord(withID: recordID)
    }

    // MARK: - Batch Operations (Private)

    /// Save multiple records in a single batch operation (up to 400 per call)
    func batchSaveToPrivate(_ records: [CKRecord]) async throws {
        guard !records.isEmpty else { return }

        // CloudKit supports up to 400 records per operation
        let batchSize = 400
        for batch in stride(from: 0, to: records.count, by: batchSize) {
            let end = min(batch + batchSize, records.count)
            let slice = Array(records[batch..<end])

            let (saveResults, _) = try await privateDatabase.modifyRecords(
                saving: slice,
                deleting: [],
                savePolicy: .allKeys,
                atomically: false
            )

            for (_, result) in saveResults {
                if case .failure(let error) = result {
                    throw error
                }
            }
        }
    }

    /// Delete multiple records in a single batch operation
    func batchDeleteFromPrivate(_ recordIDs: [CKRecord.ID]) async throws {
        guard !recordIDs.isEmpty else { return }

        let batchSize = 400
        for batch in stride(from: 0, to: recordIDs.count, by: batchSize) {
            let end = min(batch + batchSize, recordIDs.count)
            let slice = Array(recordIDs[batch..<end])

            let (_, deleteResults) = try await privateDatabase.modifyRecords(
                saving: [],
                deleting: slice,
                savePolicy: .allKeys,
                atomically: false
            )

            for (_, result) in deleteResults {
                if case .failure(let error) = result {
                    // Ignore "not found" errors for already-deleted records
                    if let ckError = error as? CKError, ckError.code == .unknownItem {
                        continue
                    }
                    throw error
                }
            }
        }
    }

    // MARK: - Batch Operations (Public)

    /// Save multiple records to the public database in batches
    func batchSaveToPublic(_ records: [CKRecord]) async throws {
        guard !records.isEmpty else { return }

        let batchSize = 400
        for batch in stride(from: 0, to: records.count, by: batchSize) {
            let end = min(batch + batchSize, records.count)
            let slice = Array(records[batch..<end])

            let (saveResults, _) = try await publicDatabase.modifyRecords(
                saving: slice,
                deleting: [],
                savePolicy: .allKeys,
                atomically: false
            )

            for (_, result) in saveResults {
                if case .failure(let error) = result {
                    throw error
                }
            }
        }
    }

    /// Delete multiple records from the public database in batches
    func batchDeleteFromPublic(_ recordIDs: [CKRecord.ID]) async throws {
        guard !recordIDs.isEmpty else { return }

        let batchSize = 400
        for batch in stride(from: 0, to: recordIDs.count, by: batchSize) {
            let end = min(batch + batchSize, recordIDs.count)
            let slice = Array(recordIDs[batch..<end])

            let (_, deleteResults) = try await publicDatabase.modifyRecords(
                saving: [],
                deleting: slice,
                savePolicy: .allKeys,
                atomically: false
            )

            for (_, result) in deleteResults {
                if case .failure(let error) = result {
                    if let ckError = error as? CKError, ckError.code == .unknownItem {
                        continue
                    }
                    throw error
                }
            }
        }
    }

    // MARK: - Conflict-Aware Save (Public)

    /// Save a record to the public database, automatically resolving conflicts by re-fetching and retrying
    func saveToPublicWithConflictResolution(_ record: CKRecord, mergeFields: (CKRecord, CKRecord) -> Void) async throws {
        do {
            try await saveToPublic(record)
        } catch let error as CKError where error.code == .serverRecordChanged {
            // Conflict: server has a newer version. Fetch it, merge, and retry.
            guard let serverRecord = error.userInfo[CKRecordChangedErrorServerRecordKey] as? CKRecord else {
                throw error
            }
            mergeFields(serverRecord, record)
            try await saveToPublic(serverRecord)
        }
    }

    // MARK: - Public Database (Leaderboard data)

    func saveToPublic(_ record: CKRecord) async throws {
        // Use modifyRecords with allKeys policy to handle both creates and updates
        let (saveResults, _) = try await publicDatabase.modifyRecords(
            saving: [record],
            deleting: [],
            savePolicy: .allKeys,  // Overwrites server record completely
            atomically: false
        )

        // Check if save succeeded
        for (_, result) in saveResults {
            if case .failure(let error) = result {
                throw error
            }
        }
    }

    func saveToPublicAndReturn(_ record: CKRecord) async throws -> CKRecord {
        let (saveResults, _) = try await publicDatabase.modifyRecords(
            saving: [record],
            deleting: [],
            savePolicy: .allKeys,
            atomically: false
        )

        for (_, result) in saveResults {
            switch result {
            case .success(let savedRecord):
                return savedRecord
            case .failure(let error):
                throw error
            }
        }

        throw CKError(.unknownItem)
    }

    func fetchFromPublic(recordID: CKRecord.ID) async throws -> CKRecord? {
        do {
            return try await publicDatabase.record(for: recordID)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    func fetchFromPublic(recordType: String, predicate: NSPredicate, sortDescriptors: [NSSortDescriptor]? = nil, limit: Int = 100) async throws -> [CKRecord] {
        let query = CKQuery(recordType: recordType, predicate: predicate)
        if let sortDescriptors = sortDescriptors {
            query.sortDescriptors = sortDescriptors
        }
        do {
            let (results, _) = try await publicDatabase.records(matching: query, resultsLimit: limit)
            return results.compactMap { try? $0.1.get() }
        } catch let error as CKError where error.code == .unknownItem {
            // Schema doesn't exist yet
            return []
        }
    }

    func fetchFromPublicWithCursor(
        recordType: String,
        predicate: NSPredicate,
        sortDescriptors: [NSSortDescriptor],
        limit: Int,
        cursor: CKQueryOperation.Cursor?
    ) async throws -> (records: [CKRecord], cursor: CKQueryOperation.Cursor?) {
        if let cursor = cursor {
            let (results, newCursor) = try await publicDatabase.records(continuingMatchFrom: cursor, resultsLimit: limit)
            let records = results.compactMap { try? $0.1.get() }
            return (records, newCursor)
        } else {
            let query = CKQuery(recordType: recordType, predicate: predicate)
            query.sortDescriptors = sortDescriptors
            let (results, newCursor) = try await publicDatabase.records(matching: query, resultsLimit: limit)
            let records = results.compactMap { try? $0.1.get() }
            return (records, newCursor)
        }
    }

    func deleteFromPublic(recordID: CKRecord.ID) async throws {
        try await publicDatabase.deleteRecord(withID: recordID)
    }

    // MARK: - User Profile Operations

    func fetchUserProfile(byFriendCode code: String) async throws -> CKRecord? {
        let predicate = NSPredicate(format: "friendCode == %@", code.uppercased())
        do {
            let results = try await fetchFromPublic(recordType: "UserProfile", predicate: predicate, limit: 1)
            return results.first
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    func fetchUserProfile(byUserID userID: String) async throws -> CKRecord? {
        let predicate = NSPredicate(format: "userID == %@", userID)
        AppLogger.cloudKit.debug("fetchUserProfile byUserID: \(userID)")
        do {
            let results = try await fetchFromPublic(recordType: "UserProfile", predicate: predicate, limit: 1)
            AppLogger.cloudKit.debug("fetchUserProfile returned \(results.count) records")
            return results.first
        } catch let error as CKError where error.code == .unknownItem {
            AppLogger.cloudKit.debug("fetchUserProfile: schema doesn't exist")
            return nil
        } catch {
            AppLogger.cloudKit.error("fetchUserProfile ERROR: \(error.localizedDescription)")
            throw error
        }
    }

    func searchUserProfiles(byUsername query: String) async throws -> [CKRecord] {
        let predicate = NSPredicate(format: "username BEGINSWITH %@", query.lowercased())
        do {
            return try await fetchFromPublic(recordType: "UserProfile", predicate: predicate, limit: 20)
        } catch let error as CKError where error.code == .unknownItem {
            return []
        }
    }

    func fetchLeaderboard(category: String, friendsOnly: Bool, friendIDs: [String]) async throws -> [CKRecord] {
        // If friendsOnly with no friends, return empty (avoid IN query with empty array)
        if friendsOnly && friendIDs.isEmpty {
            return []
        }

        let predicate: NSPredicate
        if friendsOnly {
            predicate = NSPredicate(format: "userID IN %@", friendIDs)
        } else {
            predicate = NSPredicate(format: "isPublic == YES")
        }

        let sortDescriptor = NSSortDescriptor(key: category, ascending: false)

        do {
            return try await fetchFromPublic(
                recordType: "UserProfile",
                predicate: predicate,
                sortDescriptors: [sortDescriptor],
                limit: 100
            )
        } catch let error as CKError where error.code == .unknownItem {
            // Schema doesn't exist yet - return empty until someone creates a profile
            return []
        }
    }

    // MARK: - Friend Connection Operations

    func fetchFriendConnections(forUserID userID: String) async throws -> [CKRecord] {
        // CloudKit doesn't support OR in predicates, so we need two separate queries
        AppLogger.cloudKit.debug("fetchFriendConnections for userID: \(userID)")

        var allRecords: [CKRecord] = []
        var seenRecordIDs = Set<String>()

        // Query 1: Where user is the requester
        let predicate1 = NSPredicate(format: "requesterID == %@ AND status == %@", userID, "accepted")
        AppLogger.cloudKit.debug("fetchFriendConnections query 1: \(predicate1)")
        do {
            let records1 = try await fetchFromPublic(recordType: "FriendConnection", predicate: predicate1)
            AppLogger.cloudKit.debug("fetchFriendConnections query 1 returned \(records1.count) records")
            for record in records1 {
                if !seenRecordIDs.contains(record.recordID.recordName) {
                    seenRecordIDs.insert(record.recordID.recordName)
                    allRecords.append(record)
                }
            }
        } catch let error as CKError where error.code == .unknownItem {
            AppLogger.cloudKit.debug("fetchFriendConnections query 1: schema doesn't exist yet")
        } catch {
            AppLogger.cloudKit.error("fetchFriendConnections query 1 ERROR: \(error.localizedDescription)")
            // Continue to try the second query
        }

        // Query 2: Where user is the target
        let predicate2 = NSPredicate(format: "targetID == %@ AND status == %@", userID, "accepted")
        AppLogger.cloudKit.debug("fetchFriendConnections query 2: \(predicate2)")
        do {
            let records2 = try await fetchFromPublic(recordType: "FriendConnection", predicate: predicate2)
            AppLogger.cloudKit.debug("fetchFriendConnections query 2 returned \(records2.count) records")
            for record in records2 {
                if !seenRecordIDs.contains(record.recordID.recordName) {
                    seenRecordIDs.insert(record.recordID.recordName)
                    allRecords.append(record)
                }
            }
        } catch let error as CKError where error.code == .unknownItem {
            AppLogger.cloudKit.debug("fetchFriendConnections query 2: schema doesn't exist yet")
        } catch {
            AppLogger.cloudKit.error("fetchFriendConnections query 2 ERROR: \(error.localizedDescription)")
        }

        AppLogger.cloudKit.debug("fetchFriendConnections total: \(allRecords.count) records")
        return allRecords
    }

    func fetchPendingRequests(forUserID userID: String) async throws -> [CKRecord] {
        let predicate = NSPredicate(format: "targetID == %@ AND status == %@", userID, "pending")
        AppLogger.cloudKit.debug("fetchPendingRequests for targetID: \(userID)")
        AppLogger.cloudKit.debug("fetchPendingRequests predicate: \(predicate)")
        do {
            let records = try await fetchFromPublic(recordType: "FriendConnection", predicate: predicate)
            AppLogger.cloudKit.debug("fetchPendingRequests returned \(records.count) records")
            for record in records {
                let requesterID = record["requesterID"] as? String ?? "nil"
                let targetID = record["targetID"] as? String ?? "nil"
                let status = record["status"] as? String ?? "nil"
                AppLogger.cloudKit.debug("  - Record: requesterID=\(requesterID), targetID=\(targetID), status=\(status)")
            }
            return records
        } catch let error as CKError where error.code == .unknownItem {
            AppLogger.cloudKit.debug("fetchPendingRequests: schema doesn't exist yet")
            return []
        } catch {
            AppLogger.cloudKit.error("fetchPendingRequests ERROR: \(error.localizedDescription)")
            throw error
        }
    }

    func fetchSentRequests(forUserID userID: String) async throws -> [CKRecord] {
        let predicate = NSPredicate(format: "requesterID == %@ AND status == %@", userID, "pending")
        AppLogger.cloudKit.debug("fetchSentRequests for requesterID: \(userID)")
        do {
            let records = try await fetchFromPublic(recordType: "FriendConnection", predicate: predicate)
            AppLogger.cloudKit.debug("fetchSentRequests returned \(records.count) records")
            return records
        } catch let error as CKError where error.code == .unknownItem {
            AppLogger.cloudKit.debug("fetchSentRequests: schema doesn't exist yet")
            return []
        } catch {
            AppLogger.cloudKit.error("fetchSentRequests ERROR: \(error.localizedDescription)")
            throw error
        }
    }

    // MARK: - Friend Code Generation

    static func generateFriendCode() -> String {
        let chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        return String((0..<8).map { _ in chars.randomElement()! })
    }

    // MARK: - CloudKit Subscriptions

    /// Create or update a CloudKit query subscription
    @discardableResult
    func createSubscription(
        recordType: String,
        predicate: NSPredicate,
        subscriptionID: String,
        notificationInfo: CKSubscription.NotificationInfo,
        options: CKQuerySubscription.Options
    ) async -> Bool {
        guard isAvailable else {
            AppLogger.cloudKit.info("Skipping subscription \(subscriptionID): CloudKit unavailable")
            return false
        }

        let subscription = CKQuerySubscription(
            recordType: recordType,
            predicate: predicate,
            subscriptionID: subscriptionID,
            options: options
        )
        subscription.notificationInfo = notificationInfo

        do {
            try await publicDatabase.save(subscription)
            AppLogger.cloudKit.info("Created subscription: \(subscriptionID)")
            return true
        } catch let error as CKError where error.code == .serverRejectedRequest {
            // Subscription might already exist, try to update it
            do {
                // First delete existing, then recreate
                try await publicDatabase.deleteSubscription(withID: subscriptionID)
                try await publicDatabase.save(subscription)
                AppLogger.cloudKit.info("Updated subscription: \(subscriptionID)")
                return true
            } catch {
                AppLogger.cloudKit.error("Failed to update subscription \(subscriptionID): \(error.localizedDescription)")
                return false
            }
        } catch {
            AppLogger.cloudKit.error("Failed to create subscription \(subscriptionID): \(error.localizedDescription)")
            return false
        }
    }

    /// Remove a CloudKit subscription
    func removeSubscription(subscriptionID: String) async {
        do {
            try await publicDatabase.deleteSubscription(withID: subscriptionID)
            AppLogger.cloudKit.info("Removed subscription: \(subscriptionID)")
        } catch let error as CKError where error.code == .unknownItem {
            // Subscription doesn't exist, that's fine
            AppLogger.cloudKit.debug("Subscription \(subscriptionID) not found (already removed)")
        } catch {
            AppLogger.cloudKit.error("Failed to remove subscription \(subscriptionID): \(error.localizedDescription)")
        }
    }

    /// Fetch all active subscriptions
    func fetchAllSubscriptions() async -> [CKSubscription] {
        do {
            return try await publicDatabase.allSubscriptions()
        } catch {
            AppLogger.cloudKit.error("Failed to fetch subscriptions: \(error.localizedDescription)")
            return []
        }
    }
}
