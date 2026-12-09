import Foundation
import CloudKit
import os

/// A month's worth of drinks of one type and brand, tracked outside FridgeCig
/// (a notes app, tally marks…) and added later so they show up in Wrapped.
///
/// These are deliberately not `DrinkEntry`s: they have no day or time, so they
/// only feed Wrapped's totals, ounces, caffeine, type/brand breakdowns and
/// month chart. Streaks, badges, the leaderboard and the Stats tab never see them.
struct ImportedDrinkTotal: Equatable, Hashable {
    let year: Int
    /// 1–12
    let month: Int
    let type: DrinkType
    let brand: BeverageBrand
    let count: Int
}

/// Stores imported monthly totals locally and syncs them to the user's private
/// iCloud database as a single JSON record (same approach as `BadgeStore`).
@MainActor
final class ImportedTotalsStore: ObservableObject {
    /// One month of imports. `updatedAt` resolves conflicts between devices:
    /// the most recently edited version of a month wins.
    struct MonthImport: Codable, Equatable {
        /// "Regular Can|Diet Coke" → count (DrinkType and BeverageBrand raw values).
        var counts: [String: Int]
        var updatedAt: Date
    }

    /// Keyed by "yyyy-MM", e.g. "2026-03".
    @Published private(set) var months: [String: MonthImport] = [:]

    var cloudKitManager: CloudKitManager?

    private let saveKey = "ImportedMonthTotals"
    private let recordType = "ImportedTotals"
    private let recordIDKey = "ImportedTotalsRecordID"
    private var cloudRecordID: CKRecord.ID?
    private var pendingUpload: Task<Void, Never>?

    init() {
        load()
        if let name = UserDefaults.standard.string(forKey: recordIDKey) {
            cloudRecordID = CKRecord.ID(recordName: name)
        }
    }

    // MARK: - Reading

    func count(year: Int, month: Int, type: DrinkType, brand: BeverageBrand) -> Int {
        months[Self.monthKey(year, month)]?.counts[Self.countKey(type, brand)] ?? 0
    }

    func monthTotal(year: Int, month: Int) -> Int {
        months[Self.monthKey(year, month)]?.counts.values.reduce(0, +) ?? 0
    }

    func yearTotal(_ year: Int) -> Int {
        (1...12).reduce(0) { $0 + monthTotal(year: year, month: $1) }
    }

    func totals(for year: Int) -> [ImportedDrinkTotal] {
        (1...12).flatMap { month -> [ImportedDrinkTotal] in
            guard let counts = months[Self.monthKey(year, month)]?.counts else { return [] }
            return counts.compactMap { key, count in
                guard count > 0, let (type, brand) = Self.parseCountKey(key) else { return nil }
                return ImportedDrinkTotal(year: year, month: month, type: type, brand: brand, count: count)
            }
        }
    }

    // MARK: - Writing

    func setCount(_ count: Int, year: Int, month: Int, type: DrinkType, brand: BeverageBrand) {
        let key = Self.monthKey(year, month)
        var monthImport = months[key] ?? MonthImport(counts: [:], updatedAt: Date())
        let clamped = max(0, min(count, 999))
        if clamped == 0 {
            monthImport.counts.removeValue(forKey: Self.countKey(type, brand))
        } else {
            monthImport.counts[Self.countKey(type, brand)] = clamped
        }
        monthImport.updatedAt = Date()
        // Keep an emptied month (with its new date) so the clear syncs to other devices.
        months[key] = monthImport
        save()
        scheduleUpload()
    }

    /// Account deletion: forget everything locally. The cloud record is removed by
    /// `AccountDeletionService`.
    func clearAll() {
        pendingUpload?.cancel()
        months = [:]
        cloudRecordID = nil
        UserDefaults.standard.removeObject(forKey: saveKey)
        UserDefaults.standard.removeObject(forKey: recordIDKey)
    }

    // MARK: - Sync

    func performSync() async {
        guard let cloudKitManager, cloudKitManager.isAvailable else { return }
        do {
            let cloud = try await fetchFromCloud()
            let merged = Self.merge(months, cloud)
            if merged != months {
                months = merged
                save()
            }
            if merged != cloud {
                try await uploadToCloud()
            }
        } catch {
            AppLogger.sync.error("Imported totals sync failed: \(error.localizedDescription)")
        }
    }

    /// Per month, the most recently edited version wins.
    static func merge(_ a: [String: MonthImport], _ b: [String: MonthImport]) -> [String: MonthImport] {
        a.merging(b) { local, remote in remote.updatedAt > local.updatedAt ? remote : local }
    }

    /// Edits come in bursts of +/- taps; upload once they settle.
    private func scheduleUpload() {
        pendingUpload?.cancel()
        pendingUpload = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            do {
                try await self.uploadToCloud()
            } catch {
                AppLogger.sync.error("Imported totals upload failed: \(error.localizedDescription)")
            }
        }
    }

    private func fetchFromCloud() async throws -> [String: MonthImport] {
        guard let cloudKitManager else { return [:] }
        let records = try await cloudKitManager.fetchFromPrivate(recordType: recordType)
        guard let record = records.first,
              let json = record["monthsJSON"] as? String,
              let data = json.data(using: .utf8) else {
            return [:]
        }
        cloudRecordID = record.recordID
        UserDefaults.standard.set(record.recordID.recordName, forKey: recordIDKey)
        return try JSONDecoder().decode([String: MonthImport].self, from: data)
    }

    private func uploadToCloud() async throws {
        guard let cloudKitManager, cloudKitManager.isAvailable else { return }
        let data = try JSONEncoder().encode(months)
        guard let json = String(data: data, encoding: .utf8) else { return }

        let record = cloudRecordID.map { CKRecord(recordType: recordType, recordID: $0) }
            ?? CKRecord(recordType: recordType)
        record["monthsJSON"] = json
        try await cloudKitManager.saveToPrivate(record)
        cloudRecordID = record.recordID
        UserDefaults.standard.set(record.recordID.recordName, forKey: recordIDKey)
    }

    // MARK: - Local storage

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: saveKey) else { return }
        do {
            months = try JSONDecoder().decode([String: MonthImport].self, from: data)
        } catch {
            AppLogger.store.error("Failed to load imported totals: \(error.localizedDescription)")
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(months) {
            UserDefaults.standard.set(data, forKey: saveKey)
        }
    }

    // MARK: - Keys

    static func monthKey(_ year: Int, _ month: Int) -> String {
        String(format: "%04d-%02d", year, month)
    }

    static func countKey(_ type: DrinkType, _ brand: BeverageBrand) -> String {
        "\(type.rawValue)|\(brand.rawValue)"
    }

    static func parseCountKey(_ key: String) -> (DrinkType, BeverageBrand)? {
        let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2,
              let type = DrinkType(rawValue: parts[0]),
              let brand = BeverageBrand(rawValue: parts[1]) else { return nil }
        return (type, brand)
    }
}
