import Foundation
import CloudKit
import Combine
import os

@MainActor
class IdentityService: ObservableObject {
    @Published var currentIdentity: UserIdentity?
    @Published var currentProfile: UserProfile? {
        // Mirror to Supabase (debounced) during the CloudKit → Supabase rollout.
        didSet { if let currentProfile { SupabaseService.shared.scheduleProfileMirror(currentProfile) } }
    }
    @Published var state: IdentityState = .loading
    @Published var error: IdentityError?

    enum IdentityState: Equatable {
        case loading
        case noIdentity
        case ready
        case error
    }

    enum IdentityError: Error, LocalizedError {
        case cloudKitUnavailable
        case saveFailed(Error)
        case fetchFailed(Error)

        var errorDescription: String? {
            switch self {
            case .cloudKitUnavailable:
                return "Sign in to iCloud to create a profile. Open Settings, tap your name, then iCloud, and make sure FridgeCig is turned on."
            case .saveFailed(let error):
                return "Failed to save: \(error.localizedDescription)"
            case .fetchFailed(let error):
                return "Failed to fetch: \(error.localizedDescription)"
            }
        }
    }

    private let cloudKitManager: CloudKitManager
    private let localIdentityKey = "LocalUserIdentity"
    private var profileRecordID: CKRecord.ID?
    private var identityRecordID: CKRecord.ID?

    init(cloudKitManager: CloudKitManager) {
        self.cloudKitManager = cloudKitManager
        SupabaseService.shared.configure(cloudKitManager: cloudKitManager)
    }

    // MARK: - Initialization

    func initialize() async {
        state = .loading

        #if DEBUG && targetEnvironment(simulator)
        // Marketing captures: a made-up profile that is never saved anywhere.
        if DemoSocialData.isActive {
            (currentIdentity, currentProfile) = DemoSocialData.identity()
            state = .ready
            return
        }
        #endif

        // Check for local cache first
        if let localIdentity = loadLocalIdentity() {
            currentIdentity = localIdentity
        }

        // Check iCloud status
        await cloudKitManager.checkAccountStatus()

        if cloudKitManager.isAvailable {
            // Try to fetch from private iCloud (with retry)
            var fetchedIdentity: (UserIdentity, CKRecord.ID)?
            var fetchAttempts = 0
            let maxAttempts = 2

            while fetchedIdentity == nil && fetchAttempts < maxAttempts {
                fetchedIdentity = try? await fetchIdentityFromCloud()
                if fetchedIdentity == nil && fetchAttempts < maxAttempts - 1 {
                    // Wait a bit before retry
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                }
                fetchAttempts += 1
            }

            if let (identity, recordID) = fetchedIdentity {
                currentIdentity = identity
                identityRecordID = recordID
                saveLocalIdentity(identity)

                // Fetch or create public profile
                await fetchOrCreateProfile()
                state = .ready
            } else if let localIdentity = currentIdentity {
                // Have local but not in cloud - sync up
                do {
                    try await saveIdentityToCloudIfSpaceAllows(localIdentity)
                    await fetchOrCreateProfile()
                } catch {
                    // Failed to sync, but still use local
                    if currentProfile == nil {
                        currentProfile = UserProfile(from: localIdentity)
                    }
                }
                state = .ready
            } else {
                // No identity anywhere
                state = .noIdentity
            }
        } else {
            // No iCloud - use local only with local profile
            if let identity = currentIdentity {
                // Create local-only profile
                if currentProfile == nil {
                    currentProfile = UserProfile(from: identity)
                }
                state = .ready
            } else {
                state = .noIdentity
            }
        }
    }

    // MARK: - Create Identity

    /// A fun default name so joining the community is a single tap.
    static func suggestedDisplayName() -> String {
        let adjectives = ["Fizzy", "Bubbly", "Crisp", "Chilled", "Iced", "Sparkling"]
        let nouns = ["Sipper", "Fan", "Legend", "Cracker", "Fiend"]
        return "\(adjectives.randomElement()!)\(nouns.randomElement()!)\(Int.random(in: 10...99))"
    }

    /// Creates a new identity and its public profile. Requires iCloud: a profile that
    /// only exists on the device shows a friend code nobody can look up, so creation
    /// fails (and nothing is kept) unless the public UserProfile record is saved. The
    /// private identity record is also required, except when the user's iCloud is full.
    func createIdentity(displayName: String) async throws {
        error = nil

        // Re-check rather than trusting the status from launch: the user may have
        // signed in or out of iCloud since then.
        await cloudKitManager.checkAccountStatus()
        guard cloudKitManager.isAvailable else {
            error = .cloudKitUnavailable
            throw IdentityError.cloudKitUnavailable
        }

        let friendCode = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).uppercased())
        let identity = UserIdentity(displayName: displayName, friendCode: friendCode)

        do {
            try await saveIdentityToCloudIfSpaceAllows(identity)
        } catch {
            AppLogger.identity.error("Identity save failed during creation: \(error.localizedDescription)")
            self.error = .saveFailed(error)
            throw IdentityError.saveFailed(error)
        }

        currentIdentity = identity
        do {
            try await fetchOrCreateProfileThrowing()
        } catch {
            AppLogger.identity.error("Profile save failed during creation: \(error.localizedDescription)")
            // Roll back so a retry starts clean instead of leaving a half-created identity.
            if let recordID = identityRecordID {
                try? await cloudKitManager.deleteFromPrivate(recordID: recordID)
            }
            currentIdentity = nil
            currentProfile = nil
            identityRecordID = nil
            profileRecordID = nil
            self.error = .saveFailed(error)
            throw IdentityError.saveFailed(error)
        }

        saveLocalIdentity(identity)
        state = .ready
    }

    // MARK: - Update Profile

    func updateDisplayName(_ name: String) async throws {
        guard var identity = currentIdentity else { return }
        identity.displayName = name
        currentIdentity = identity
        saveLocalIdentity(identity)

        if cloudKitManager.isAvailable {
            if let recordID = identityRecordID {
                let record = identity.toCKRecord(existingRecordID: recordID)
                try await cloudKitManager.saveToPrivate(record)
            }

            // Update public profile too
            if var profile = currentProfile {
                profile.displayName = name
                currentProfile = profile
                if let recordID = profileRecordID {
                    let record = profile.toCKRecord(existingRecordID: recordID)
                    try await cloudKitManager.saveToPublic(record)
                }
            }
        }
    }

    func updateUsername(_ username: String?) async throws {
        guard var identity = currentIdentity else { return }
        identity.username = username?.lowercased()
        currentIdentity = identity
        saveLocalIdentity(identity)

        if cloudKitManager.isAvailable {
            if let recordID = identityRecordID {
                let record = identity.toCKRecord(existingRecordID: recordID)
                try await cloudKitManager.saveToPrivate(record)
            }

            if var profile = currentProfile {
                profile.username = username?.lowercased()
                currentProfile = profile
                if let recordID = profileRecordID {
                    let record = profile.toCKRecord(existingRecordID: recordID)
                    try await cloudKitManager.saveToPublic(record)
                }
            }
        }
    }

    func setPublicVisibility(_ isPublic: Bool) async throws {
        guard var profile = currentProfile else { return }
        profile.isPublic = isPublic
        currentProfile = profile

        if cloudKitManager.isAvailable, let recordID = profileRecordID {
            let record = profile.toCKRecord(existingRecordID: recordID)
            try await cloudKitManager.saveToPublic(record)
        }
    }

    func saveProfile() async throws {
        guard let profile = currentProfile, let recordID = profileRecordID else { return }
        if cloudKitManager.isAvailable {
            let record = profile.toCKRecord(existingRecordID: recordID)
            try await cloudKitManager.saveToPublic(record)
        }
    }

    // MARK: - Stats Sync

    func syncStats(from drinkStore: DrinkStore, badgeStore: BadgeStore? = nil) async throws {
        guard var profile = currentProfile else { return }

        // Run pattern detection on entries
        let patternResult = EntryValidator.detectSuspiciousPatterns(entries: drinkStore.entries)

        profile.updateStats(
            streak: drinkStore.streakDays,
            weeklyDrinks: drinkStore.thisWeekCount,
            weeklyOunces: drinkStore.thisWeekOunces,
            monthlyDrinks: drinkStore.thisMonthCount,
            monthlyOunces: drinkStore.thisMonthOunces,
            allTimeDrinks: drinkStore.allTimeCount,
            allTimeOunces: drinkStore.allTimeOunces,
            entryCount: drinkStore.entries.count,
            patternResult: patternResult
        )

        if let badgeStore {
            profile.earnedBadgeIDs = badgeStore.unlockedBadges.keys.filter { $0 != Badge.relapseID }
        }

        currentProfile = profile

        if cloudKitManager.isAvailable, let recordID = profileRecordID {
            let record = profile.toCKRecord(existingRecordID: recordID)
            try await cloudKitManager.saveToPublic(record)
        }
    }

    // MARK: - Private Helpers

    private func fetchIdentityFromCloud() async throws -> (UserIdentity, CKRecord.ID)? {
        do {
            let records = try await cloudKitManager.fetchFromPrivate(recordType: UserIdentity.recordType)
            guard let record = records.first,
                  let identity = UserIdentity(from: record) else {
                return nil
            }
            return (identity, record.recordID)
        } catch {
            // If fetch fails (schema not set up, etc.), return nil
            AppLogger.identity.error("Identity fetch failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func saveIdentityToCloud(_ identity: UserIdentity) async throws {
        let record = identity.toCKRecord()
        try await cloudKitManager.saveToPrivate(record)
        identityRecordID = record.recordID
    }

    /// Private records count against the user's own iCloud storage, but the public
    /// profile doesn't, so a full iCloud shouldn't keep anyone off the leaderboard.
    /// The identity stays on the device and `initialize()` retries on every launch.
    private func saveIdentityToCloudIfSpaceAllows(_ identity: UserIdentity) async throws {
        do {
            try await saveIdentityToCloud(identity)
        } catch let error as CKError where error.code == .quotaExceeded {
            AppLogger.identity.warning("iCloud storage is full; keeping identity on device only for now")
        }
    }

    private func fetchOrCreateProfile() async {
        do {
            try await fetchOrCreateProfileThrowing()
        } catch {
            self.error = .fetchFailed(error)
        }
    }

    private func fetchOrCreateProfileThrowing() async throws {
        guard let identity = currentIdentity else { return }

        if let record = try await cloudKitManager.fetchUserProfile(byUserID: identity.userIDString) {
            currentProfile = UserProfile(from: record)
            profileRecordID = record.recordID
        } else {
            // Create new public profile
            let profile = UserProfile(from: identity)
            let record = profile.toCKRecord()
            try await cloudKitManager.saveToPublic(record)
            currentProfile = profile
            profileRecordID = record.recordID
        }
    }

    // MARK: - Local Storage

    private func loadLocalIdentity() -> UserIdentity? {
        guard let data = UserDefaults.standard.data(forKey: localIdentityKey) else {
            return nil
        }
        return try? JSONDecoder().decode(UserIdentity.self, from: data)
    }

    private func saveLocalIdentity(_ identity: UserIdentity) {
        if let data = try? JSONEncoder().encode(identity) {
            UserDefaults.standard.set(data, forKey: localIdentityKey)
        }
    }

    // MARK: - Reset

    func resetIdentity() async {
        UserDefaults.standard.removeObject(forKey: localIdentityKey)
        currentIdentity = nil
        currentProfile = nil
        profileRecordID = nil
        identityRecordID = nil
        state = .noIdentity
    }
}

