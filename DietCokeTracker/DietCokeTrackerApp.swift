import SwiftUI
import Combine
import RevenueCat
import os

@main
struct DietCokeTrackerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @StateObject private var store = DrinkStore()
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var badgeStore = BadgeStore()
    @StateObject private var stateCanStore = StateCanStore()
    @StateObject private var importedTotalsStore = ImportedTotalsStore()
    @StateObject private var preferences = UserPreferences()
    @StateObject private var milestoneService = MilestoneCardService()
    @StateObject private var recapService = WeeklyRecapService()

    // Social/Leaderboard services
    @StateObject private var cloudKitManager: CloudKitManager
    @StateObject private var identityService: IdentityService
    @StateObject private var friendService: FriendConnectionService
    @StateObject private var drinkSyncService: DrinkSyncService
    @StateObject private var activityService: ActivityFeedService
    @StateObject private var globalFeedService: GlobalFeedService

    // Notification service
    @StateObject private var notificationService: NotificationService

    // Subscription service
    @StateObject private var purchaseService = PurchaseService.shared

    // Review prompt service
    @StateObject private var reviewService = ReviewPromptService()

    // Offline support
    @StateObject private var networkMonitor = NetworkMonitor.shared
    @StateObject private var offlineQueue = OfflineQueue.shared

    // Deep link handler
    @StateObject private var deepLinkHandler = DeepLinkHandler.shared

    // Theme manager
    @StateObject private var themeManager = ThemeManager()

    init() {
        let ckManager = CloudKitManager()
        _cloudKitManager = StateObject(wrappedValue: ckManager)
        _identityService = StateObject(wrappedValue: IdentityService(cloudKitManager: ckManager))
        _friendService = StateObject(wrappedValue: FriendConnectionService(cloudKitManager: ckManager))
        _drinkSyncService = StateObject(wrappedValue: DrinkSyncService(cloudKitManager: ckManager))
        _activityService = StateObject(wrappedValue: ActivityFeedService(cloudKitManager: ckManager))
        _globalFeedService = StateObject(wrappedValue: GlobalFeedService(cloudKitManager: ckManager))
        _notificationService = StateObject(wrappedValue: NotificationService(cloudKitManager: ckManager))

        // Configure RevenueCat - Replace with your API key from RevenueCat dashboard
        PurchaseService.shared.configure(apiKey: "appl_cbqDsdjUplQQKgcSBAFeMuyCHlo")

        // Configure TelemetryDeck analytics
        TelemetryService.initialize()
    }

    private func refreshStreakReminder() async {
        await notificationService.refreshStreakReminder(
            hasLoggedToday: store.hasLoggedToday,
            streakAtRisk: store.streakThroughYesterday
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(badgeStore)
                .environmentObject(stateCanStore)
                .environmentObject(importedTotalsStore)
                .environmentObject(preferences)
                .environmentObject(cloudKitManager)
                .environmentObject(identityService)
                .environmentObject(friendService)
                .environmentObject(purchaseService)
                .environmentObject(milestoneService)
                .environmentObject(recapService)
                .environmentObject(activityService)
                .environmentObject(globalFeedService)
                .environmentObject(notificationService)
                .environmentObject(reviewService)
                .environmentObject(networkMonitor)
                .environmentObject(offlineQueue)
                .environmentObject(deepLinkHandler)
                .environmentObject(themeManager)
                .onOpenURL { url in
                    _ = deepLinkHandler.handleURL(url)
                }
                .onReceive(identityService.$currentIdentity) { identity in
                    ShareCardService.inviteIdentity = identity.map { ($0.friendCode, $0.displayName) }
                }
                // Friend badges: Plus One at 1, Fridge Pack at 3 (iPhone and Android friends both count).
                .onReceive(friendService.$friends) { friends in
                    #if DEBUG
                    if UserDefaults.standard.bool(forKey: "screenshotDemo") { return }
                    #endif
                    if friends.count >= 1 { badgeStore.unlock("plus_one") }
                    if friends.count >= 3 { badgeStore.unlock("fridge_pack") }
                }
                .task {
                    InboxService.shared.observe(activityService: activityService, friendService: friendService)
                    TelemetryService.appOpened(
                        launchCount: preferences.appLaunchCount,
                        hasCompletedOnboarding: preferences.hasCompletedOnboarding
                    )

                    // Migrate photos from legacy app group container to main app container
                    PhotoStorage.migrateIfNeeded()

                    // Set up sync services
                    store.syncService = drinkSyncService
                    badgeStore.cloudKitManager = cloudKitManager
                    stateCanStore.cloudKitManager = cloudKitManager
                    importedTotalsStore.cloudKitManager = cloudKitManager

                    // Connect notification service to app delegate
                    appDelegate.notificationService = notificationService

                    // Initialize identity and sync data
                    await identityService.initialize()
                    await store.performSync()
                    await badgeStore.performSync()
                    await stateCanStore.performSync()
                    await importedTotalsStore.performSync()
                    badgeStore.checkStateCanBadges(collectedCount: stateCanStore.collectedCount)

                    // Load subscription offerings and check status
                    await purchaseService.loadOfferings()
                    await purchaseService.checkSubscriptionStatus()

                    // Sync subscription status and drink entries to Apple Watch
                    WatchConnectivityManager.shared.sendSubscriptionStatus(purchaseService.isPremium)
                    WatchConnectivityManager.shared.syncEntriesToWatch(store.allEntries)

                    // Configure theme manager with purchase service
                    themeManager.configure(purchaseService: purchaseService)

                    // Grant monthly streak freezes for Pro users
                    preferences.grantMonthlyFreezesIfNeeded(isPremium: purchaseService.isPremium)

                    // Auto-use freeze for yesterday if streak would break
                    preferences.autoUseFreezesIfNeeded(entries: store.entries)

                    // Update notification authorization status
                    await notificationService.updateAuthorizationStatus()
                    await refreshStreakReminder()
                }
                .onChange(of: scenePhase) { _, phase in
                    // Reminders are one-shot; a new day or a widget/Siri log
                    // while backgrounded both need a fresh plan.
                    if phase == .active {
                        Task { await refreshStreakReminder() }
                    }
                }
                .onChange(of: identityService.state) { _, newState in
                    // Sync stats when identity becomes ready (e.g., after profile creation)
                    if newState == .ready {
                        Task {
                            try? await identityService.syncStats(from: store, badgeStore: badgeStore)

                            // Load friends first so downstream services have the data
                            if let userID = identityService.currentProfile?.userIDString {
                                await friendService.loadFriends(forUserID: userID)

                                // Fetch blocked users and configure filtering across all feeds
                                let blockedIDs = (try? await friendService.fetchBlockedUserIDs(forUserID: userID)) ?? []
                                activityService.configure(blockedUserIDs: blockedIDs)
                                globalFeedService.configure(blockedUserIDs: blockedIDs)

                                // Configure activity service with current user
                                activityService.configure(
                                    currentUserID: userID,
                                    friendIDs: Array(friendService.friendIDs),
                                    profilePhotoID: identityService.currentProfile?.profilePhotoID,
                                    profileEmoji: identityService.currentProfile?.profileEmoji
                                )
                                activityService.updateAvatarMap(from: friendService.friends)

                                // Configure notification service with current user
                                await notificationService.configure(
                                    userID: userID,
                                    friendIDs: Array(friendService.friendIDs)
                                )

                                // Refresh global leaderboard standing so rank-based
                                // nudges (weekly recap, "you got passed") stay current.
                                if let entries = try? await friendService.fetchLeaderboard(
                                    category: .weeklyDrinks,
                                    scope: .global,
                                    currentUserID: userID
                                ), let me = entries.first(where: { $0.isCurrentUser }) {
                                    await notificationService.updateLeaderboardStanding(
                                        rank: me.rank,
                                        total: entries.count,
                                        category: .weeklyDrinks
                                    )
                                }
                            }
                        }
                    }
                }
                .onChange(of: identityService.currentProfile?.profilePhotoID) { _, _ in
                    if let profile = identityService.currentProfile {
                        activityService.configure(
                            currentUserID: profile.userIDString,
                            friendIDs: Array(friendService.friendIDs),
                            profilePhotoID: profile.profilePhotoID,
                            profileEmoji: profile.profileEmoji
                        )
                    }
                }
                .onChange(of: identityService.currentProfile?.profileEmoji) { _, _ in
                    if let profile = identityService.currentProfile {
                        activityService.configure(
                            currentUserID: profile.userIDString,
                            friendIDs: Array(friendService.friendIDs),
                            profilePhotoID: profile.profilePhotoID,
                            profileEmoji: profile.profileEmoji
                        )
                    }
                }
                .onChange(of: friendService.friends) { _, _ in
                    // Update activity service when friends list changes
                    if let userID = identityService.currentProfile?.userIDString {
                        activityService.configure(
                            currentUserID: userID,
                            friendIDs: Array(friendService.friendIDs),
                            profilePhotoID: identityService.currentProfile?.profilePhotoID,
                            profileEmoji: identityService.currentProfile?.profileEmoji
                        )
                        activityService.updateAvatarMap(from: friendService.friends)

                        // Sync friend stats to widget
                        let friendStats = friendService.friends.map {
                            SharedDataManager.FriendStat(
                                name: $0.displayName,
                                streak: $0.currentStreak,
                                allTimeDrinks: $0.allTimeDrinks
                            )
                        }
                        SharedDataManager.saveFriendStats(friendStats)

                        // Update notification service when friends list changes
                        Task {
                            await notificationService.updateFriends(Array(friendService.friendIDs))
                        }
                    }
                }
                .onReceive(store.entriesDidChange.debounce(for: .seconds(2), scheduler: RunLoop.main)) { _ in
                    Task {
                        try? await identityService.syncStats(from: store, badgeStore: badgeStore)
                    }
                }
                .onReceive(store.entriesDidChange) { _ in
                    Task { await refreshStreakReminder() }

                    // Check for drink count milestones
                    let username = identityService.currentProfile?.username
                    milestoneService.checkForMilestones(
                        drinkCount: store.allTimeCount,
                        streakDays: store.streakDays,
                        username: username
                    )
                }
                .onReceive(store.drinkAdded) { entry, photo, visibility in
                    AppLogger.general.debug("Received drinkAdded notification for: \(entry.type.displayName) visibility: \(visibility.rawValue)")

                    TelemetryService.drinkLogged(
                        entry: entry,
                        hasPhoto: photo != nil,
                        visibility: visibility,
                        totalDrinks: store.allTimeCount
                    )

                    guard let userID = identityService.currentProfile?.userIDString,
                          let displayName = identityService.currentProfile?.displayName else {
                        AppLogger.general.debug("No identity found, skipping activity post")
                        return
                    }

                    AppLogger.activity.debug("Posting drink activity for user: \(displayName)")
                    let isPremium = purchaseService.isPremium
                    Task {
                        await activityService.postDrinkActivity(
                            type: entry.type,
                            note: entry.note,
                            photo: photo,
                            userID: userID,
                            displayName: displayName,
                            entryID: entry.id.uuidString,
                            isPremium: isPremium,
                            rating: entry.rating,
                            ounces: entry.ounces,
                            specialEdition: entry.specialEdition,
                            brand: entry.brand,
                            stateCode: entry.stateCode,
                            visibility: visibility
                        )
                    }
                }
                .onReceive(stateCanStore.stateCollected) { _ in
                    // Check for state-can collection milestone badges (half / all 52).
                    badgeStore.checkStateCanBadges(collectedCount: stateCanStore.collectedCount)
                }
                .onReceive(badgeStore.badgeUnlocked) { badge in
                    TelemetryService.badgeUnlocked(badge)

                    // Post badge unlock to activity feed
                    guard let userID = identityService.currentProfile?.userIDString,
                          let displayName = identityService.currentProfile?.displayName else { return }

                    let isPremium = purchaseService.isPremium
                    Task {
                        await activityService.postBadgeActivity(
                            badge: badge,
                            userID: userID,
                            displayName: displayName,
                            isPremium: isPremium
                        )
                    }
                }
                .onReceive(store.streakChanged) { newStreak in
                    TelemetryService.streakReached(days: newStreak)

                    // Post streak milestone to activity feed
                    guard let userID = identityService.currentProfile?.userIDString,
                          let displayName = identityService.currentProfile?.displayName else { return }

                    let isPremium = purchaseService.isPremium
                    Task {
                        await activityService.postStreakActivity(
                            days: newStreak,
                            userID: userID,
                            displayName: displayName,
                            isPremium: isPremium
                        )
                    }
                }
                .onReceive(store.drinkDeleted) { entry in
                    TelemetryService.drinkDeleted()

                    // Delete drink activity from activity feed
                    guard let userID = identityService.currentProfile?.userIDString else { return }

                    Task {
                        await activityService.deleteDrinkActivity(
                            entryID: entry.id.uuidString,
                            userID: userID
                        )
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .networkBecameAvailable)) { _ in
                    // Sync when network becomes available
                    Task {
                        AppLogger.sync.info("Network became available, syncing...")
                        await store.performSync()
                        await badgeStore.performSync()
                        await stateCanStore.performSync()
                        await importedTotalsStore.performSync()
                        // Re-check state-can milestone badges in case sync brought
                        // in collections from another device that crossed a threshold.
                        badgeStore.checkStateCanBadges(collectedCount: stateCanStore.collectedCount)

                        // Process any queued offline operations
                        await offlineQueue.processQueue(networkMonitor: networkMonitor) { operation in
                            return await processOfflineOperation(operation)
                        }
                    }
                }
                .onChange(of: purchaseService.isPremium) { _, isPremium in
                    // Sync subscription status to Apple Watch
                    WatchConnectivityManager.shared.sendSubscriptionStatus(isPremium)
                }
                .onReceive(activityService.globalPhotoPosted) { activity in
                    globalFeedService.insertLocalItem(activity)
                }
        }
    }

    /// Process a queued offline operation
    private func processOfflineOperation(_ operation: OfflineQueue.PendingOperation) async -> Bool {
        // For now, we just attempt to sync - individual operation handling can be added later
        switch operation.type {
        case .syncDrink:
            await store.performSync()
            return true
        case .postActivity, .sendCheer:
            // Activity operations would be handled here
            return true
        case .sendFriendRequest, .acceptFriendRequest:
            // Friend operations would be handled here
            return true
        case .syncBadge:
            await badgeStore.performSync()
            return true
        }
    }
}
