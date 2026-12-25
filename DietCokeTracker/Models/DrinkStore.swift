import Foundation
import SwiftUI
import WidgetKit
import UIKit
import Combine
import os

@MainActor
class DrinkStore: ObservableObject {
    /// Every logged drink, Regular Coke included. History and sync use this.
    @Published private(set) var allEntries: [DrinkEntry] = [] {
        didSet { entries = allEntries.filter { $0.brand.countsTowardStats } }
    }
    /// Drinks that count: Regular Coke is left out of stats, streaks, badges and leaderboards.
    @Published private(set) var entries: [DrinkEntry] = []

    /// Regular Coke "relapses", for the shame features.
    var strayCount: Int { allEntries.count - entries.count }
    @Published var isSyncing = false
    @Published var syncError: Error?

    /// Publisher that emits when entries change (for stats sync)
    let entriesDidChange = PassthroughSubject<Void, Never>()

    /// Publisher that emits when a new drink is added (for activity feed)
    let drinkAdded = PassthroughSubject<(entry: DrinkEntry, photo: UIImage?, visibility: PostVisibility), Never>()

    /// Publisher that emits when a drink is deleted (for activity feed cleanup)
    let drinkDeleted = PassthroughSubject<DrinkEntry, Never>()

    /// Publisher that emits when streak changes (for activity feed milestones)
    let streakChanged = PassthroughSubject<Int, Never>()

    private let saveKey = "DietCokeEntries"
    private var lastKnownStreak: Int = 0

    /// Sync service for CloudKit (set by app on launch)
    var syncService: DrinkSyncService?

    // MARK: - Rate Limiting State

    /// Last time an entry was added (for rate limiting)

    init() {
        loadEntries()
        setupWatchNotifications()
    }

    // MARK: - Watch Connectivity

    private func setupWatchNotifications() {
        NotificationCenter.default.addObserver(
            forName: .watchDidAddEntry,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self,
                  let entry = notification.userInfo?["entry"] as? DrinkEntry else { return }

            Task { @MainActor in
                self.mergeEntryFromWatch(entry)
            }
        }
    }

    private func mergeEntryFromWatch(_ entry: DrinkEntry) {
        // Check if entry already exists (avoid duplicates)
        guard !allEntries.contains(where: { $0.id == entry.id }) else {
            AppLogger.store.debug("Entry from Watch already exists, skipping")
            return
        }

        AppLogger.store.info("Merging entry from Watch: \(entry.type.displayName)")

        // Track streak before adding
        let streakBefore = streakDays

        allEntries.append(entry)
        allEntries.sort { $0.timestamp > $1.timestamp }
        saveEntries()
        WatchConnectivityManager.shared.syncNewEntryToWatch(entry)

        // Check if streak changed
        let streakAfter = streakDays
        if streakAfter != streakBefore {
            lastKnownStreak = streakAfter
            streakChanged.send(streakAfter)
        }

        // Sync rate limiting to shared storage
        SharedDataManager.recordEntryAdded()

        // Notify for activity feed posting
        drinkAdded.send((entry: entry, photo: nil, visibility: .onlyMe))

        // Sync to cloud
        Task {
            do {
                try await syncService?.uploadEntry(entry)
            } catch {
                AppLogger.sync.error("Failed to upload watch entry: \(error.localizedDescription)")
                self.syncError = error
            }
        }

        // Log to HealthKit (non-critical)
        Task {
            do {
                try await HealthKitManager.shared.logDrink(entry: entry)
            } catch {
                AppLogger.healthKit.error("Failed to log watch entry to HealthKit: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Rate Limiting

    /// Check if a new entry can be added (rate limiting)
    func canAddEntry() -> EntryValidator.ValidationResult {
        return EntryValidator.canAddEntry(recentAddTimes: SharedDataManager.recentAddTimes())
    }

    /// Validate a timestamp before allowing entry
    func validateTimestamp(_ date: Date) -> EntryValidator.ValidationResult {
        return EntryValidator.validateTimestamp(date)
    }

    /// Validate custom ounces amount
    func validateOunces(_ ounces: Double) -> EntryValidator.ValidationResult {
        return EntryValidator.validateOunces(ounces)
    }

    /// Check if entry would be a duplicate
    func checkDuplicate(ounces: Double, type: DrinkType) -> EntryValidator.ValidationResult {
        return EntryValidator.isDuplicate(
            ounces: ounces,
            type: type,
            existingEntries: allEntries
        )
    }

    /// Full validation before adding a drink
    func validateNewEntry(
        type: DrinkType,
        customOunces: Double?,
        timestamp: Date = Date()
    ) -> EntryValidator.ValidationResult {
        // Check rate limiting
        let rateResult = canAddEntry()
        if !rateResult.isValid {
            return rateResult
        }

        // Check timestamp
        let timestampResult = validateTimestamp(timestamp)
        if !timestampResult.isValid {
            return timestampResult
        }

        // Check ounces if custom
        if let oz = customOunces {
            let ouncesResult = validateOunces(oz)
            if !ouncesResult.isValid {
                return ouncesResult
            }
        }

        // Check duplicate
        let ounces = customOunces ?? type.ounces
        let duplicateResult = checkDuplicate(ounces: ounces, type: type)
        if !duplicateResult.isValid {
            return duplicateResult
        }

        // Daily ounce cap, for the day the drink is dated
        let calendar = Calendar.current
        let dayOunces = allEntries
            .filter { calendar.isDate($0.timestamp, inSameDayAs: timestamp) }
            .reduce(0) { $0 + $1.ounces }
        let dailyResult = EntryValidator.validateDailyOunces(currentDailyOunces: dayOunces, newOunces: ounces)
        if !dailyResult.isValid {
            return dailyResult
        }

        return .valid()
    }

    // MARK: - CloudKit Sync

    /// Perform full sync with CloudKit
    func performSync() async {
        guard let syncService = syncService else { return }

        isSyncing = true
        defer { isSyncing = false }

        do {
            let merged = try await syncService.performFullSync(localEntries: allEntries)
            allEntries = merged
            saveEntries(triggerCloudSync: false)
            WatchConnectivityManager.shared.syncEntriesToWatch(allEntries)
        } catch {
            AppLogger.sync.error("Sync failed: \(error.localizedDescription)")
            syncError = error
        }
    }

    // MARK: - CRUD Operations

    func addEntry(_ entry: DrinkEntry) {
        // Track streak before adding
        let streakBefore = streakDays

        allEntries.append(entry)
        allEntries.sort { $0.timestamp > $1.timestamp }
        saveEntries()
        WatchConnectivityManager.shared.syncNewEntryToWatch(entry)

        // Check if streak changed
        let streakAfter = streakDays
        if streakAfter != streakBefore {
            lastKnownStreak = streakAfter
            streakChanged.send(streakAfter)
        }

        // Sync rate limiting to shared storage (for widgets/watch)
        SharedDataManager.recordEntryAdded()

        // Sync to cloud
        Task {
            do {
                try await syncService?.uploadEntry(entry)
            } catch {
                AppLogger.sync.error("Failed to upload entry: \(error.localizedDescription)")
                self.syncError = error
            }
        }
    }

    func addDrink(type: DrinkType, brand: BeverageBrand = .dietCoke, note: String? = nil, specialEdition: SpecialEdition? = nil, customOunces: Double? = nil, rating: DrinkRating? = nil, photo: UIImage? = nil, stateCode: String? = nil, price: Double? = nil, placeName: String? = nil, visibility: PostVisibility = .friends, timestamp: Date = Date()) {
        var photoFilename: String? = nil

        // Save photo if provided
        if let photo = photo {
            let filename = PhotoStorage.generateFilename()
            if PhotoStorage.savePhoto(photo, filename: filename) {
                photoFilename = filename
            }
        }

        let entry = DrinkEntry(type: type, brand: brand, timestamp: timestamp, note: note, specialEdition: specialEdition, customOunces: customOunces, rating: rating, photoFilename: photoFilename, stateCode: stateCode, price: price, placeName: placeName)
        addEntry(entry)

        // Notify for activity feed posting
        AppLogger.store.debug("Sending drinkAdded notification for: \(entry.type.displayName)")
        drinkAdded.send((entry: entry, photo: photo, visibility: visibility))

        // Log to HealthKit if enabled (non-critical)
        Task {
            do {
                try await HealthKitManager.shared.logDrink(entry: entry)
            } catch {
                AppLogger.healthKit.error("Failed to log drink to HealthKit: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Badge Integration

    func checkBadges(with badgeStore: BadgeStore) {
        badgeStore.checkAchievements(entries: entries, streak: streakDays)
        if strayCount > 0 { badgeStore.unlock(Badge.relapseID) }
    }

    func deleteEntry(_ entry: DrinkEntry) {
        // Delete associated photo if exists
        if let photoFilename = entry.photoFilename {
            PhotoStorage.deletePhoto(filename: photoFilename)
        }
        allEntries.removeAll { $0.id == entry.id }
        saveEntries()
        WatchConnectivityManager.shared.syncDeletedEntryToWatch(id: entry.id)

        // Update rate limiting state (clears cooldown if deleted entry was most recent)

        // Notify for activity feed deletion
        drinkDeleted.send(entry)

        // Sync deletion to cloud and HealthKit
        Task {
            do {
                try await syncService?.deleteEntry(entry)
            } catch {
                AppLogger.sync.error("Failed to delete entry from cloud: \(error.localizedDescription)")
                self.syncError = error
            }
            do {
                try await HealthKitManager.shared.deleteDrink(entry: entry)
            } catch {
                AppLogger.healthKit.error("Failed to delete drink from HealthKit: \(error.localizedDescription)")
            }
        }
    }

    func deleteEntries(at offsets: IndexSet) {
        // Collect entries to delete for cloud sync
        let entriesToDelete = offsets.map { allEntries[$0] }

        // Delete associated photos
        for entry in entriesToDelete {
            if let photoFilename = entry.photoFilename {
                PhotoStorage.deletePhoto(filename: photoFilename)
            }
        }
        allEntries.remove(atOffsets: offsets)
        saveEntries()
        for entry in entriesToDelete {
            WatchConnectivityManager.shared.syncDeletedEntryToWatch(id: entry.id)
        }

        // Update rate limiting state (clears cooldown if deleted entries included most recent)

        // Notify for activity feed deletion
        for entry in entriesToDelete {
            drinkDeleted.send(entry)
        }

        // Sync deletions to cloud and HealthKit
        Task {
            for entry in entriesToDelete {
                do {
                    try await syncService?.deleteEntry(entry)
                } catch {
                    AppLogger.sync.error("Failed to delete entry from cloud: \(error.localizedDescription)")
                    self.syncError = error
                }
                do {
                    try await HealthKitManager.shared.deleteDrink(entry: entry)
                } catch {
                    AppLogger.healthKit.error("Failed to delete drink from HealthKit: \(error.localizedDescription)")
                }
            }
        }
    }

    func updateNote(for entry: DrinkEntry, note: String?) {
        if let index = allEntries.firstIndex(where: { $0.id == entry.id }) {
            var updated = allEntries[index]
            updated.note = note
            allEntries[index] = updated
            saveEntries()
            syncEntry(updated)
        }
    }

    func updateTimestamp(for entry: DrinkEntry, timestamp: Date) {
        if let index = allEntries.firstIndex(where: { $0.id == entry.id }) {
            var updated = allEntries[index]
            updated.timestamp = timestamp
            allEntries[index] = updated
            allEntries.sort { $0.timestamp > $1.timestamp }
            saveEntries()
            syncEntry(updated)
        }
    }

    func updateRating(for entry: DrinkEntry, rating: DrinkRating?) {
        if let index = allEntries.firstIndex(where: { $0.id == entry.id }) {
            var updated = allEntries[index]
            updated.rating = rating
            allEntries[index] = updated
            saveEntries()
            syncEntry(updated)
        }
    }

    func updatePrice(for entry: DrinkEntry, price: Double?) {
        if let index = allEntries.firstIndex(where: { $0.id == entry.id }) {
            var updated = allEntries[index]
            guard updated.price != price else { return }
            updated.price = price
            allEntries[index] = updated
            saveEntries()
            syncEntry(updated)
        }
    }

    func updateCustomOunces(for entry: DrinkEntry, customOunces: Double?) {
        if let index = allEntries.firstIndex(where: { $0.id == entry.id }) {
            var updated = allEntries[index]
            updated.customOunces = customOunces
            allEntries[index] = updated
            saveEntries()
            syncEntry(updated)
        }
    }

    func updateStateCode(for entry: DrinkEntry, stateCode: String?) {
        if let index = allEntries.firstIndex(where: { $0.id == entry.id }) {
            var updated = allEntries[index]
            updated.stateCode = stateCode
            allEntries[index] = updated
            saveEntries()
            syncEntry(updated)
        }
    }

    private func syncEntry(_ entry: DrinkEntry) {
        WatchConnectivityManager.shared.syncUpdatedEntryToWatch(entry)
        Task {
            do {
                try await syncService?.updateEntry(entry)
            } catch {
                AppLogger.sync.error("Failed to sync entry update: \(error.localizedDescription)")
                self.syncError = error
            }
        }
    }

    // MARK: - Statistics

    var todayCount: Int {
        entries.todayEntries.count
    }

    var todayOunces: Double {
        entries.todayEntries.totalOunces
    }

    var thisWeekCount: Int {
        entries.thisWeekEntries.count
    }

    var thisWeekOunces: Double {
        entries.thisWeekEntries.totalOunces
    }

    var thisMonthCount: Int {
        entries.thisMonthEntries.count
    }

    var thisMonthOunces: Double {
        entries.thisMonthEntries.totalOunces
    }

    var allTimeCount: Int {
        entries.count
    }

    var allTimeOunces: Double {
        entries.totalOunces
    }

    var averagePerDay: Double {
        guard !entries.isEmpty else { return 0 }
        let grouped = entries.groupedByDay()
        return Double(entries.count) / Double(grouped.count)
    }

    var mostPopularType: DrinkType? {
        let grouped = entries.groupedByType()
        return grouped.max(by: { $0.value.count < $1.value.count })?.key
    }

    var streakDays: Int {
        let frozen = Set(SharedDataManager.sharedDefaults?.stringArray(forKey: "usedFreezeDates") ?? [])
        return streakDays(frozenDates: frozen)
    }

    /// Streak counted through yesterday — what's "at risk" before today's log.
    var streakThroughYesterday: Int {
        let frozen = Set(SharedDataManager.sharedDefaults?.stringArray(forKey: "usedFreezeDates") ?? [])
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        return streakDays(frozenDates: frozen, endingOn: yesterday)
    }

    var hasLoggedToday: Bool {
        let calendar = Calendar.current
        return entries.contains { calendar.isDateInToday($0.timestamp) }
    }

    /// The most recently logged entry, used to prefill the add-drink form.
    var mostRecentEntry: DrinkEntry? {
        entries.max(by: { $0.timestamp < $1.timestamp })
    }

    func streakDays(frozenDates: Set<String>, endingOn endDate: Date = Date()) -> Int {
        guard !entries.isEmpty else { return 0 }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: endDate)
        var streak = 0
        var checkDate = today
        let daysWithEntries = Set(entries.map { calendar.startOfDay(for: $0.timestamp) })
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        while true {
            let hasEntry = daysWithEntries.contains(checkDate)
            let isFrozen = frozenDates.contains(formatter.string(from: checkDate))

            if hasEntry || isFrozen {
                streak += 1
                guard let previousDay = calendar.date(byAdding: .day, value: -1, to: checkDate) else {
                    break
                }
                checkDate = previousDay
            } else {
                break
            }
        }

        return streak
    }

    func entriesForDate(_ date: Date) -> [DrinkEntry] {
        entries.entries(for: date)
    }

    func countByType() -> [DrinkType: Int] {
        Dictionary(grouping: entries) { $0.type }
            .mapValues { $0.count }
    }

    func ouncesLast7Days() -> [(date: Date, ounces: Double)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        return (0..<7).compactMap { dayOffset in
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else {
                return nil
            }
            let dayEntries = entries.entries(for: date)
            return (date: date, ounces: dayEntries.totalOunces)
        }.reversed()
    }

    // MARK: - Persistence (App Groups for Widget sharing)

    private var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: SharedDataManager.appGroupID)
    }

    private func saveEntries(triggerCloudSync: Bool = true) {
        // Snapshot value-type array for off-main encoding.
        let snapshot = allEntries
        let key = saveKey
        let defaults = sharedDefaults

        if triggerCloudSync {
            entriesDidChange.send()
        }

        Task.detached(priority: .utility) {
            do {
                let data = try JSONEncoder().encode(snapshot)
                defaults?.set(data, forKey: key)
                WidgetCenter.shared.reloadAllTimelines()
            } catch {
                await MainActor.run {
                    AppLogger.store.error("Failed to save entries: \(error.localizedDescription)")
                }
            }
        }
    }

    private func loadEntries() {
        guard let data = sharedDefaults?.data(forKey: saveKey) else {
            return
        }

        do {
            allEntries = try JSONDecoder().decode([DrinkEntry].self, from: data)
            allEntries.sort { $0.timestamp > $1.timestamp }
        } catch {
            AppLogger.store.error("Failed to load entries: \(error.localizedDescription)")
        }
    }

    // MARK: - Debug/Testing

    #if DEBUG
    func addSampleData() {
        let calendar = Calendar.current
        let types = DrinkType.allCases

        for dayOffset in 0..<30 {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: Date()) else { continue }

            let count = Int.random(in: 1...5)
            for _ in 0..<count {
                let type = types.randomElement()!
                let hour = Int.random(in: 8...22)
                let minute = Int.random(in: 0...59)

                var components = calendar.dateComponents([.year, .month, .day], from: date)
                components.hour = hour
                components.minute = minute

                if let timestamp = calendar.date(from: components), timestamp <= Date() {
                    let entry = DrinkEntry(type: type, timestamp: timestamp)
                    allEntries.append(entry)
                }
            }
        }

        allEntries.sort { $0.timestamp > $1.timestamp }
        saveEntries()
        WatchConnectivityManager.shared.syncEntriesToWatch(allEntries)
    }
    #endif

    // MARK: - Data Management

    /// Clear all local drink data (used for account deletion)
    func clearAllData() {
        allEntries.removeAll()
        saveEntries()
        WatchConnectivityManager.shared.syncEntriesToWatch(allEntries)
    }
}
