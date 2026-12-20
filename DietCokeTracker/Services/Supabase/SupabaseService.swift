import Foundation
import Combine
import CloudKit
import Security
import Supabase

/// Supabase connection for public/social data.
///
/// Every install signs in anonymously (no sign-in screen). The session lives in
/// the iCloud Keychain, so a new iPhone or a reinstall picks up the same account,
/// the same way the CloudKit identity follows the user today.
///
/// Rollout: CloudKit stays the source of truth for friends and the feed until the
/// legacy backfill runs. For now this mirrors the profile and leaderboard stats,
/// claims the CloudKit-era identity, and backs the restaurant guide.
@MainActor
final class SupabaseService: ObservableObject {
    static let shared = SupabaseService()

    let client: SupabaseClient

    @Published private(set) var userID: UUID?
    @Published private(set) var lastError: String?

    private weak var cloudKitManager: CloudKitManager?
    private var mirrorTask: Task<Void, Never>?
    private var sessionTask: Task<UUID?, Never>?

    private enum Key {
        static let claimedLegacyID = "supabase.claimedLegacyID"
        static let lastClaimAttempt = "supabase.lastClaimAttempt"
    }

    private init() {
        client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.publishableKey,
            options: SupabaseClientOptions(
                auth: .init(storage: SyncedKeychainStorage(), emitLocalSessionAsInitialSession: true)
            )
        )
    }

    func configure(cloudKitManager: CloudKitManager) {
        self.cloudKitManager = cloudKitManager
    }

    // MARK: Session

    /// The signed-in user's ID, signing in anonymously the first time.
    /// Concurrent callers share one sign-in, so a fresh install creates one account.
    @discardableResult
    func ensureSession() async -> UUID? {
        if let userID { return userID }
        if let sessionTask { return await sessionTask.value }
        let task = Task { [client] () -> UUID? in
            if let session = try? await client.auth.session, !session.isExpired {
                return session.user.id
            }
            // An expired or missing session: refresh, else start a new anonymous user.
            if let session = try? await client.auth.refreshSession() {
                return session.user.id
            }
            do {
                return try await client.auth.signInAnonymously().user.id
            } catch {
                AppLogger.supabase.error("Supabase anonymous sign-in failed: \(error.localizedDescription)")
                return nil
            }
        }
        sessionTask = task
        let id = await task.value
        sessionTask = nil
        userID = id
        return id
    }

    // MARK: Profile mirror

    /// Writes the profile and leaderboard stats to Supabase a moment after the last change.
    func scheduleProfileMirror(_ profile: UserProfile) {
        #if DEBUG
        // Screenshot runs use fake people; keep them out of the real backend.
        if UserDefaults.standard.bool(forKey: "screenshotDemo") { return }
        #endif
        mirrorTask?.cancel()
        mirrorTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.mirror(profile)
        }
    }

    private func mirror(_ profile: UserProfile) async {
        guard let id = await ensureSession() else { return }
        var row = ProfileRow(id: id, profile: profile)
        do {
            try await upsert(row)
        } catch where Self.isUniqueViolation(error) {
            // A username taken by someone on Android; keep the profile without it.
            row.username = nil
            do { try await upsert(row) } catch { report(error, "profile mirror") }
        } catch {
            report(error, "profile mirror")
            return
        }
        await claimLegacyIdentityIfNeeded(legacyUserID: profile.userIDString)
    }

    private func upsert(_ row: ProfileRow) async throws {
        try await client.from("profiles").upsert(row, onConflict: "id").execute()
    }

    // MARK: Legacy claim

    /// Links this Supabase account to the CloudKit-era identity, so friends carry over.
    /// Proof: a one-time nonce written to our own public UserProfile record, which
    /// only its creator can modify; the edge function reads it back server-side.
    private func claimLegacyIdentityIfNeeded(legacyUserID: String) async {
        // Off until the claim-legacy-identity function is deployed with a CloudKit
        // server key; until then each attempt is a wasted CloudKit write.
        guard Self.legacyClaimEnabled else { return }
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: Key.claimedLegacyID) != legacyUserID else { return }
        // Once a day at most, so an undeployed function or offline CloudKit doesn't spin.
        if let last = defaults.object(forKey: Key.lastClaimAttempt) as? Date,
           Date().timeIntervalSince(last) < 24 * 3600 { return }
        defaults.set(Date(), forKey: Key.lastClaimAttempt)

        guard let cloudKitManager, cloudKitManager.isAvailable else { return }
        do {
            guard let record = try await cloudKitManager.fetchUserProfile(byUserID: legacyUserID) else { return }
            let nonce = Self.makeNonce()
            record["claimNonce"] = nonce
            try await cloudKitManager.saveToPublic(record)

            try await client.functions.invoke(
                "claim-legacy-identity",
                options: FunctionInvokeOptions(body: ClaimBody(legacyUserId: legacyUserID, nonce: nonce))
            )
            defaults.set(legacyUserID, forKey: Key.claimedLegacyID)
            AppLogger.supabase.info("Supabase: claimed legacy identity")
        } catch {
            report(error, "legacy claim")
        }
    }

    static let legacyClaimEnabled = false

    private static func makeNonce() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Account deletion

    /// Removes everything this person has in Supabase: restaurant reports, then the
    /// profile (friends, posts, cheers and reports cascade from it). Then signs out, so
    /// the next launch starts as a new anonymous account with nothing attached.
    func deleteMyData() async throws {
        mirrorTask?.cancel()
        guard let id = await ensureSession() else { return }
        try await client.from("place_reports").delete().eq("user_id", value: id.uuidString).execute()
        try await client.from("profiles").delete().eq("id", value: id.uuidString).execute()
        try? await client.auth.signOut()
        userID = nil
        UserDefaults.standard.removeObject(forKey: Key.claimedLegacyID)
        SocialBridge.shared.clear()
    }

    // MARK: Errors

    private func report(_ error: Error, _ context: String) {
        lastError = "\(context): \(error.localizedDescription)"
        AppLogger.supabase.error("Supabase \(context) failed: \(error.localizedDescription)")
    }

    private static func isUniqueViolation(_ error: Error) -> Bool {
        (error as? PostgrestError)?.code == "23505"
    }
}

// MARK: - Rows

private struct ClaimBody: Encodable {
    let legacyUserId: String
    let nonce: String
}

/// `public.profiles`. `is_premium` and `legacy_cloudkit_user_id` are server-owned.
private struct ProfileRow: Encodable {
    let id: UUID
    let displayName: String
    let friendCode: String
    var username: String?
    let isPublic: Bool
    let platform = "ios"
    let currentStreak: Int
    let weeklyDrinks: Int
    let weeklyOunces: Double
    let monthlyDrinks: Int
    let monthlyOunces: Double
    let allTimeDrinks: Int
    let allTimeOunces: Double
    let entryCount: Int
    let averageOuncesPerEntry: Double
    let statsUpdatedAt: Date
    let isSuspicious: Bool
    let suspiciousFlags: [String]
    let sharePhotosGlobally: Bool
    let earnedBadgeIds: [String]
    let profileEmoji: String?

    init(id: UUID, profile: UserProfile) {
        self.id = id
        let name = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        displayName = String((name.isEmpty ? "Sipper" : name).prefix(40))
        friendCode = profile.friendCode.uppercased()
        // The schema only takes [a-z0-9_]{3,20}; anything else stays CloudKit-only.
        username = profile.username.flatMap {
            $0.range(of: "^[a-z0-9_]{3,20}$", options: .regularExpression) != nil ? $0 : nil
        }
        isPublic = profile.isPublic
        currentStreak = max(profile.currentStreak, 0)
        weeklyDrinks = max(profile.weeklyDrinks, 0)
        weeklyOunces = max(profile.weeklyOunces, 0)
        monthlyDrinks = max(profile.monthlyDrinks, 0)
        monthlyOunces = max(profile.monthlyOunces, 0)
        allTimeDrinks = max(profile.allTimeDrinks, 0)
        allTimeOunces = max(profile.allTimeOunces, 0)
        entryCount = profile.entryCount
        averageOuncesPerEntry = profile.averageOuncesPerEntry
        statsUpdatedAt = profile.statsUpdatedAt
        isSuspicious = profile.isSuspicious
        suspiciousFlags = profile.suspiciousFlags
        sharePhotosGlobally = profile.sharePhotosGlobally
        earnedBadgeIds = profile.earnedBadgeIDs
        profileEmoji = profile.profileEmoji.map { String($0.prefix(8)) }
    }

    enum CodingKeys: String, CodingKey {
        case id, username, platform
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
        case entryCount = "entry_count"
        case averageOuncesPerEntry = "average_ounces_per_entry"
        case statsUpdatedAt = "stats_updated_at"
        case isSuspicious = "is_suspicious"
        case suspiciousFlags = "suspicious_flags"
        case sharePhotosGlobally = "share_photos_globally"
        case earnedBadgeIds = "earned_badge_ids"
        case profileEmoji = "profile_emoji"
    }
}

// MARK: - iCloud Keychain session storage

/// Keeps the Supabase session in the iCloud Keychain (synchronizable), so the
/// same anonymous account follows the user to new devices and reinstalls.
struct SyncedKeychainStorage: AuthLocalStorage {
    private let service = "co.brevinb.fridgecig.supabase"

    private func query(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecAttrSynchronizable as String: kCFBooleanTrue as Any,
        ]
    }

    func store(key: String, value: Data) throws {
        var attributes = query(key)
        SecItemDelete(attributes as CFDictionary)
        attributes[kSecValueData as String] = value
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func retrieve(key: String) throws -> Data? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
        return result as? Data
    }

    func remove(key: String) throws {
        let status = SecItemDelete(query(key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }

    struct KeychainError: Error { let status: OSStatus }
}
