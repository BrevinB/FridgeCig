import Foundation
import CloudKit
import UserNotifications
import UIKit
import os

@MainActor
class NotificationService: ObservableObject {
    @Published var preferences: NotificationPreferences {
        didSet {
            preferences.save()
            Task {
                await updateAllNotifications()
            }
        }
    }
    @Published var isAuthorized = false
    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private let cloudKitManager: CloudKitManager
    private var currentUserID: String?
    private var friendIDs: [String] = []
    private var failedSubscriptionRetryInfo: [(recordType: String, predicate: NSPredicate, subscriptionID: String, notificationInfo: CKSubscription.NotificationInfo, options: CKQuerySubscription.Options)] = []
    private var networkObserver: Any?

    // MARK: - Notification Identifiers

    private enum NotificationID {
        static let streakReminder = "streak_reminder"
        static func streakReminderDay(_ dayOffset: Int) -> String { "streak_reminder_\(dayOffset)" }
        static let dailySummary = "daily_summary"
        static let weeklySummary = "weekly_summary"
        static let leaderboardRecap = "leaderboard_recap"
        static let leaderboardDrop = "leaderboard_drop"
    }

    private enum LeaderboardDefaultsKey {
        static let lastRank = "leaderboard_last_rank"
        static let lastTotal = "leaderboard_last_total"
    }

    // MARK: - CloudKit Subscription IDs

    private enum SubscriptionID {
        static func friendRequest(userID: String) -> String { "friend-request-\(userID)" }
        static func friendAccepted(userID: String) -> String { "friend-accepted-\(userID)" }
        static func cheersReceived(userID: String) -> String { "cheers-received-\(userID)" }
        static func friendMilestones(userID: String) -> String { "friend-milestones-\(userID)" }
    }

    init(cloudKitManager: CloudKitManager) {
        self.cloudKitManager = cloudKitManager
        self.preferences = NotificationPreferences.load()
    }

    // MARK: - Authorization

    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await updateAuthorizationStatus()
            if granted {
                await registerForRemoteNotifications()
                await updateAllNotifications()
            }
            return granted
        } catch {
            AppLogger.notifications.error("Authorization error: \(error.localizedDescription)")
            return false
        }
    }

    func updateAuthorizationStatus() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
        isAuthorized = settings.authorizationStatus == .authorized
    }

    private func registerForRemoteNotifications() async {
        await MainActor.run {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    // MARK: - Configuration

    func configure(userID: String, friendIDs: [String]) async {
        let userChanged = currentUserID != userID
        let friendsChanged = self.friendIDs != friendIDs

        self.currentUserID = userID
        self.friendIDs = friendIDs

        if userChanged || friendsChanged {
            await updateCloudKitSubscriptions()
        }
    }

    func updateFriends(_ friendIDs: [String]) async {
        let changed = self.friendIDs != friendIDs
        self.friendIDs = friendIDs

        if changed {
            await updateFriendMilestonesSubscription()
        }
    }

    // MARK: - Update All Notifications

    private func updateAllNotifications() async {
        await updateLocalNotifications()
        await updateCloudKitSubscriptions()
    }

    // MARK: - Local Notifications

    private func updateLocalNotifications() async {
        await scheduleStreakReminder()
        await scheduleDailySummary()
        await scheduleWeeklySummary()
        await scheduleLeaderboardRecap()
    }

    // MARK: - Streak Reminder

    /// How many upcoming un-logged days get a reminder queued. Covers a user
    /// who stops opening the app for a few days without nagging forever.
    private static let streakReminderDays = 3

    private var hasLoggedToday = false
    private var streakAtRisk = 0

    /// Re-plan streak reminders from current drink state. Call on launch,
    /// foreground, and whenever a drink is added or deleted — reminders are
    /// one-shot, so anything that changes "logged today" must reschedule.
    func refreshStreakReminder(hasLoggedToday: Bool, streakAtRisk: Int) async {
        self.hasLoggedToday = hasLoggedToday
        self.streakAtRisk = streakAtRisk
        await scheduleStreakReminder()
    }

    func scheduleStreakReminder() async {
        let center = UNUserNotificationCenter.current()
        // Includes the legacy repeating identifier from older builds.
        let ids = [NotificationID.streakReminder]
            + (0...Self.streakReminderDays).map(NotificationID.streakReminderDay)
        center.removePendingNotificationRequests(withIdentifiers: ids)

        guard preferences.streakRemindersEnabled else { return }

        let calendar = Calendar.current
        let now = Date()
        let hour = calendar.component(.hour, from: preferences.streakReminderTime)
        let minute = calendar.component(.minute, from: preferences.streakReminderTime)

        // Today only qualifies if nothing's logged yet and the time hasn't passed.
        var reminderToday = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
        let firstOffset = (hasLoggedToday || reminderToday <= now) ? 1 : 0
        if firstOffset == 1 {
            reminderToday = calendar.date(byAdding: .day, value: 1, to: reminderToday) ?? reminderToday
        }

        // The streak still alive on the first reminder day: today's log extends
        // it, and skipping a whole day before that first reminder breaks it.
        let liveStreak: Int
        if hasLoggedToday {
            liveStreak = streakAtRisk + 1
        } else {
            liveStreak = firstOffset == 0 ? streakAtRisk : 0
        }

        for index in 0..<Self.streakReminderDays {
            guard let fireDate = calendar.date(byAdding: .day, value: index, to: reminderToday) else { continue }

            let content = UNMutableNotificationContent()
            content.sound = .default
            if index == 0 && liveStreak > 0 {
                content.title = "Don't break your \(liveStreak)-day streak! 🔥"
                content.body = "You haven't logged a drink today. One quick tap keeps it alive."
            } else {
                content.title = "Fridge check 🥤"
                content.body = "Log today's drink and start a new streak."
            }

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let request = UNNotificationRequest(
                identifier: NotificationID.streakReminderDay(index),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )

            do {
                try await center.add(request)
            } catch {
                AppLogger.notifications.error("Failed to schedule streak reminder: \(error.localizedDescription)")
            }
        }
        AppLogger.notifications.info("Scheduled \(Self.streakReminderDays) streak reminders starting \(reminderToday)")
    }

    // MARK: - Daily Summary

    func scheduleDailySummary() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [NotificationID.dailySummary])

        guard preferences.dailySummaryEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "Today's Recap"
        content.body = "See how your day stacked up!"
        content.sound = .default
        content.categoryIdentifier = "DAILY_SUMMARY"

        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: preferences.dailySummaryTime)
        let minute = calendar.component(.minute, from: preferences.dailySummaryTime)

        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
            identifier: NotificationID.dailySummary,
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
            AppLogger.notifications.info("Scheduled daily summary for \(hour):\(String(format: "%02d", minute))")
        } catch {
            AppLogger.notifications.error("Failed to schedule daily summary: \(error.localizedDescription)")
        }
    }

    // MARK: - Weekly Summary

    func scheduleWeeklySummary() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [NotificationID.weeklySummary])

        guard preferences.weeklySummaryEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "Your Week in Review"
        content.body = "See how your week stacked up!"
        content.sound = .default

        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: preferences.weeklySummaryTime)
        let minute = calendar.component(.minute, from: preferences.weeklySummaryTime)

        var dateComponents = DateComponents()
        dateComponents.weekday = 1 // Sunday
        dateComponents.hour = hour
        dateComponents.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
            identifier: NotificationID.weeklySummary,
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
            AppLogger.notifications.info("Scheduled weekly summary for Sunday \(hour):\(String(format: "%02d", minute))")
        } catch {
            AppLogger.notifications.error("Failed to schedule weekly summary: \(error.localizedDescription)")
        }
    }

    // MARK: - Leaderboard Standing

    /// Record the user's current global leaderboard position and (re)schedule
    /// the competitive nudges built from it. Called after each leaderboard fetch.
    func updateLeaderboardStanding(rank: Int, total: Int, category: LeaderboardCategory) async {
        let defaults = UserDefaults.standard
        let previousRank = defaults.object(forKey: LeaderboardDefaultsKey.lastRank) as? Int

        defaults.set(rank, forKey: LeaderboardDefaultsKey.lastRank)
        defaults.set(total, forKey: LeaderboardDefaultsKey.lastTotal)

        await scheduleLeaderboardRecap()
        await scheduleLeaderboardDropNudge(previousRank: previousRank, rank: rank, category: category)
    }

    /// Weekly "you're #N" recap, scheduled from the last known rank. The body is
    /// baked in at schedule time, so each rank refresh reschedules it.
    private func scheduleLeaderboardRecap() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [NotificationID.leaderboardRecap])

        guard preferences.leaderboardUpdatesEnabled else { return }
        guard let rank = UserDefaults.standard.object(forKey: LeaderboardDefaultsKey.lastRank) as? Int else { return }
        let total = UserDefaults.standard.integer(forKey: LeaderboardDefaultsKey.lastTotal)

        let content = UNMutableNotificationContent()
        content.title = "Leaderboard Update"
        if rank == 1 {
            content.body = "You're #1 on the global leaderboard. Defend your crown this week!"
        } else if total > 0 {
            content.body = "You're #\(rank) of \(total) on the global leaderboard. Can you climb this week?"
        } else {
            content.body = "You're #\(rank) on the global leaderboard. Can you climb this week?"
        }
        content.sound = .default
        content.categoryIdentifier = "LEADERBOARD_RECAP"

        // Sunday evening, when the weekly categories are about to reset
        var dateComponents = DateComponents()
        dateComponents.weekday = 1
        dateComponents.hour = 18
        dateComponents.minute = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
            identifier: NotificationID.leaderboardRecap,
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
            AppLogger.notifications.info("Scheduled leaderboard recap (rank #\(rank))")
        } catch {
            AppLogger.notifications.error("Failed to schedule leaderboard recap: \(error.localizedDescription)")
        }
    }

    /// If the user's rank dropped since the last check, nudge them a few hours
    /// later (by then they've usually left the app). Replaced or cleared on the
    /// next rank refresh, so it never stacks.
    private func scheduleLeaderboardDropNudge(previousRank: Int?, rank: Int, category: LeaderboardCategory) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [NotificationID.leaderboardDrop])

        guard preferences.leaderboardUpdatesEnabled,
              let previousRank, rank > previousRank else { return }

        let content = UNMutableNotificationContent()
        content.title = "You got passed!"
        content.body = "You slipped from #\(previousRank) to #\(rank) in \(category.rawValue). Time to crack open a cold one."
        content.sound = .default
        content.categoryIdentifier = "LEADERBOARD_DROP"

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 4 * 60 * 60, repeats: false)
        let request = UNNotificationRequest(
            identifier: NotificationID.leaderboardDrop,
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
            AppLogger.notifications.info("Scheduled leaderboard drop nudge (#\(previousRank) -> #\(rank))")
        } catch {
            AppLogger.notifications.error("Failed to schedule leaderboard drop nudge: \(error.localizedDescription)")
        }
    }

    // MARK: - CloudKit Subscriptions

    private func updateCloudKitSubscriptions() async {
        guard let userID = currentUserID else {
            AppLogger.notifications.info("No user ID, skipping CloudKit subscriptions")
            return
        }

        guard cloudKitManager.isAvailable else {
            AppLogger.notifications.info("CloudKit unavailable, deferring subscription setup")
            listenForNetworkRecovery()
            return
        }

        // Clear previous failures before retrying
        failedSubscriptionRetryInfo = []

        await updateFriendRequestSubscription(userID: userID)
        await updateFriendAcceptedSubscription(userID: userID)
        await updateCheersSubscription(userID: userID)
        await updateFriendMilestonesSubscription()

        if !failedSubscriptionRetryInfo.isEmpty {
            AppLogger.notifications.info("\(self.failedSubscriptionRetryInfo.count) subscriptions failed, will retry when network is available")
            listenForNetworkRecovery()
        }
    }

    private func listenForNetworkRecovery() {
        guard networkObserver == nil else { return }
        networkObserver = NotificationCenter.default.addObserver(
            forName: .networkBecameAvailable,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.retryFailedSubscriptions()
            }
        }
    }

    func retryFailedSubscriptions() async {
        guard !failedSubscriptionRetryInfo.isEmpty else { return }
        guard cloudKitManager.isAvailable else { return }

        AppLogger.notifications.info("Retrying \(self.failedSubscriptionRetryInfo.count) failed subscriptions")
        let retries = failedSubscriptionRetryInfo
        failedSubscriptionRetryInfo = []

        for info in retries {
            let success = await cloudKitManager.createSubscription(
                recordType: info.recordType,
                predicate: info.predicate,
                subscriptionID: info.subscriptionID,
                notificationInfo: info.notificationInfo,
                options: info.options
            )
            if !success {
                failedSubscriptionRetryInfo.append(info)
            }
        }

        if failedSubscriptionRetryInfo.isEmpty {
            // All succeeded, remove the observer
            if let observer = networkObserver {
                NotificationCenter.default.removeObserver(observer)
                networkObserver = nil
            }
            AppLogger.notifications.info("All subscription retries succeeded")
        } else {
            AppLogger.notifications.info("\(self.failedSubscriptionRetryInfo.count) subscriptions still failing")
        }
    }

    private func updateFriendRequestSubscription(userID: String) async {
        let subscriptionID = SubscriptionID.friendRequest(userID: userID)

        if preferences.friendRequestsEnabled {
            let predicate = NSPredicate(format: "targetID == %@ AND status == %@", userID, "pending")
            let notificationInfo = CKSubscription.NotificationInfo()
            notificationInfo.alertLocalizationKey = "New friend request"
            notificationInfo.soundName = "default"
            notificationInfo.shouldBadge = true

            let success = await cloudKitManager.createSubscription(
                recordType: "FriendConnection",
                predicate: predicate,
                subscriptionID: subscriptionID,
                notificationInfo: notificationInfo,
                options: [.firesOnRecordCreation]
            )
            if !success {
                failedSubscriptionRetryInfo.append((recordType: "FriendConnection", predicate: predicate, subscriptionID: subscriptionID, notificationInfo: notificationInfo, options: [.firesOnRecordCreation]))
            }
        } else {
            await cloudKitManager.removeSubscription(subscriptionID: subscriptionID)
        }
    }

    private func updateFriendAcceptedSubscription(userID: String) async {
        let subscriptionID = SubscriptionID.friendAccepted(userID: userID)

        if preferences.friendAcceptedEnabled {
            let predicate = NSPredicate(format: "requesterID == %@ AND status == %@", userID, "accepted")
            let notificationInfo = CKSubscription.NotificationInfo()
            notificationInfo.alertLocalizationKey = "Friend request accepted"
            notificationInfo.soundName = "default"
            notificationInfo.shouldBadge = true

            let success = await cloudKitManager.createSubscription(
                recordType: "FriendConnection",
                predicate: predicate,
                subscriptionID: subscriptionID,
                notificationInfo: notificationInfo,
                options: [.firesOnRecordUpdate]
            )
            if !success {
                failedSubscriptionRetryInfo.append((recordType: "FriendConnection", predicate: predicate, subscriptionID: subscriptionID, notificationInfo: notificationInfo, options: [.firesOnRecordUpdate]))
            }
        } else {
            await cloudKitManager.removeSubscription(subscriptionID: subscriptionID)
        }
    }

    private func updateCheersSubscription(userID: String) async {
        let subscriptionID = SubscriptionID.cheersReceived(userID: userID)

        if preferences.cheersReceivedEnabled {
            let predicate = NSPredicate(format: "userID == %@", userID)
            let notificationInfo = CKSubscription.NotificationInfo()
            notificationInfo.alertLocalizationKey = "Someone reacted to your post"
            // Tapping it opens Social's notifications, which say who and with what.
            notificationInfo.category = "CHEERS"
            notificationInfo.soundName = "default"
            notificationInfo.shouldBadge = true

            let success = await cloudKitManager.createSubscription(
                recordType: "ActivityItem",
                predicate: predicate,
                subscriptionID: subscriptionID,
                notificationInfo: notificationInfo,
                options: [.firesOnRecordUpdate]
            )
            if !success {
                failedSubscriptionRetryInfo.append((recordType: "ActivityItem", predicate: predicate, subscriptionID: subscriptionID, notificationInfo: notificationInfo, options: [.firesOnRecordUpdate]))
            }
        } else {
            await cloudKitManager.removeSubscription(subscriptionID: subscriptionID)
        }
    }

    private func updateFriendMilestonesSubscription() async {
        guard let userID = currentUserID else { return }
        let subscriptionID = SubscriptionID.friendMilestones(userID: userID)

        if preferences.friendMilestonesEnabled && !friendIDs.isEmpty {
            // Note: CloudKit has limits on IN predicate arrays. For large friend lists,
            // you might need to create multiple subscriptions or use a different approach
            let predicate = NSPredicate(
                format: "userID IN %@ AND (type == %@ OR type == %@)",
                friendIDs, "badgeUnlock", "streakMilestone"
            )
            let notificationInfo = CKSubscription.NotificationInfo()
            notificationInfo.alertLocalizationKey = "A friend hit a milestone!"
            notificationInfo.soundName = "default"
            notificationInfo.shouldBadge = true

            let success = await cloudKitManager.createSubscription(
                recordType: "ActivityItem",
                predicate: predicate,
                subscriptionID: subscriptionID,
                notificationInfo: notificationInfo,
                options: [.firesOnRecordCreation]
            )
            if !success {
                failedSubscriptionRetryInfo.append((recordType: "ActivityItem", predicate: predicate, subscriptionID: subscriptionID, notificationInfo: notificationInfo, options: [.firesOnRecordCreation]))
            }
        } else {
            await cloudKitManager.removeSubscription(subscriptionID: subscriptionID)
        }
    }

    // MARK: - Push Notification Handling

    func handleRemoteNotification(userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo) else {
            return .noData
        }

        // Handle CloudKit subscription notification
        if let queryNotification = notification as? CKQueryNotification,
           let subscriptionID = queryNotification.subscriptionID {

            AppLogger.notifications.debug("Received push for subscription: \(subscriptionID)")

            // Determine notification type based on subscription ID
            if subscriptionID.hasPrefix("friend-request-") {
                await handleFriendRequestNotification(queryNotification)
            } else if subscriptionID.hasPrefix("friend-accepted-") {
                await handleFriendAcceptedNotification(queryNotification)
            } else if subscriptionID.hasPrefix("cheers-received-") {
                await handleCheersNotification(queryNotification)
            } else if subscriptionID.hasPrefix("friend-milestones-") {
                await handleFriendMilestoneNotification(queryNotification)
            }

            return .newData
        }

        return .noData
    }

    private func handleFriendRequestNotification(_ notification: CKQueryNotification) async {
        // Fetch the friend connection record to get requester info
        guard let recordID = notification.recordID else { return }

        do {
            if let record = try await cloudKitManager.fetchFromPublic(recordID: recordID) {
                let requesterID = record["requesterID"] as? String ?? ""

                // Fetch requester profile to get their display name
                if let profile = try await cloudKitManager.fetchUserProfile(byUserID: requesterID) {
                    let displayName = profile["displayName"] as? String ?? "Someone"
                    await showLocalNotification(
                        title: "New Friend Request",
                        body: "\(displayName) wants to be your friend!",
                        categoryIdentifier: "FRIEND_REQUEST"
                    )
                }
            }
        } catch {
            AppLogger.notifications.error("Error handling friend request: \(error.localizedDescription)")
        }
    }

    private func handleFriendAcceptedNotification(_ notification: CKQueryNotification) async {
        guard let recordID = notification.recordID else { return }

        do {
            if let record = try await cloudKitManager.fetchFromPublic(recordID: recordID) {
                let targetID = record["targetID"] as? String ?? ""

                if let profile = try await cloudKitManager.fetchUserProfile(byUserID: targetID) {
                    let displayName = profile["displayName"] as? String ?? "Someone"
                    await showLocalNotification(
                        title: "Friend Request Accepted",
                        body: "\(displayName) accepted your friend request!",
                        categoryIdentifier: "FRIEND_ACCEPTED"
                    )
                }
            }
        } catch {
            AppLogger.notifications.error("Error handling friend accepted: \(error.localizedDescription)")
        }
    }

    private func handleCheersNotification(_ notification: CKQueryNotification) async {
        await showLocalNotification(
            title: "New reaction!",
            body: "Someone reacted to your post. Tap to see who.",
            categoryIdentifier: "CHEERS"
        )
    }

    private func handleFriendMilestoneNotification(_ notification: CKQueryNotification) async {
        guard let recordID = notification.recordID else { return }

        do {
            if let record = try await cloudKitManager.fetchFromPublic(recordID: recordID) {
                let displayName = record["displayName"] as? String ?? "A friend"
                let activityType = record["type"] as? String ?? ""

                let body: String
                if activityType == "badgeUnlock" {
                    body = "\(displayName) earned a new badge!"
                } else if activityType == "streakMilestone" {
                    body = "\(displayName) hit a streak milestone!"
                } else {
                    body = "\(displayName) achieved something awesome!"
                }

                await showLocalNotification(
                    title: "Friend Milestone",
                    body: body,
                    categoryIdentifier: "FRIEND_MILESTONE"
                )
            }
        } catch {
            AppLogger.notifications.error("Error handling friend milestone: \(error.localizedDescription)")
        }
    }

    private func showLocalNotification(title: String, body: String, categoryIdentifier: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = categoryIdentifier

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil // Immediate
        )

        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            AppLogger.notifications.error("Failed to show notification: \(error.localizedDescription)")
        }
    }

    // MARK: - Debug

    #if DEBUG
    func testFriendRequestNotification() async {
        await showLocalNotification(
            title: "New Friend Request",
            body: "TestUser wants to be your friend!",
            categoryIdentifier: "FRIEND_REQUEST"
        )
    }

    func testCheersNotification() async {
        await showLocalNotification(
            title: "New reaction!",
            body: "Someone reacted to your post. Tap to see who.",
            categoryIdentifier: "CHEERS"
        )
    }

    func testFriendMilestoneNotification() async {
        await showLocalNotification(
            title: "Friend Milestone",
            body: "TestFriend earned a new badge!",
            categoryIdentifier: "FRIEND_MILESTONE"
        )
    }

    func testStreakReminder() async {
        await showLocalNotification(
            title: "Don't break your streak!",
            body: "You haven't logged a drink today. Keep that streak going!",
            categoryIdentifier: "STREAK_REMINDER"
        )
    }

    func listPendingNotifications() async {
        let center = UNUserNotificationCenter.current()
        let requests = await center.pendingNotificationRequests()
        AppLogger.notifications.debug("Pending notifications (\(requests.count)):")
        for request in requests {
            AppLogger.notifications.debug("  - \(request.identifier): \(request.content.title)")
        }
    }

    func listCloudKitSubscriptions() async {
        let subscriptions = await cloudKitManager.fetchAllSubscriptions()
        AppLogger.notifications.debug("CloudKit subscriptions (\(subscriptions.count)):")
        for subscription in subscriptions {
            AppLogger.notifications.debug("  - \(subscription.subscriptionID)")
        }
    }
    #endif
}
