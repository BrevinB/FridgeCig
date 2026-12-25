import Foundation
import os

struct SharedDataManager {
    static let appGroupID = "group.co.brevinb.fridgecig"
    static let entriesKey = "DietCokeEntries"
    static let defaultBrandKey = "defaultBeverageBrand"
    static let recentAddTimesKey = "recentEntryAddTimes"

    /// Serial queue for coordinated access to shared data between app, widgets, and watch extension
    private static let accessQueue = DispatchQueue(label: "com.fridgecig.shareddata", qos: .userInitiated)

    static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    // MARK: - Rate Limiting

    /// Several drinks can be added back to back (catching up at the end of the day),
    /// but no more than `burstLimit` within `burstWindow`, so nobody can spam their
    /// way up the leaderboard. Counts when drinks were *added*, not their drink time.
    static let burstLimit = 5
    static let burstWindow: TimeInterval = 10 * 60

    /// Seconds until another drink can be added, or nil if one can be added now.
    static func burstWait(addTimes: [Date], now: Date = Date()) -> TimeInterval? {
        let recent = addTimes
            .filter { $0 <= now && now.timeIntervalSince($0) < burstWindow }
            .sorted()
        guard recent.count >= burstLimit else { return nil }
        // The oldest of the last `burstLimit` adds has to age out of the window.
        let oldest = recent[recent.count - burstLimit]
        return burstWindow - now.timeIntervalSince(oldest)
    }

    static func burstMessage(wait: TimeInterval) -> String {
        let minutes = max(1, Int((wait / 60).rounded(.up)))
        return "That's \(burstLimit) drinks in a few minutes! To keep the leaderboard fair, you can add more in \(minutes) min."
    }

    /// When the most recent drinks were added, from the app or a widget.
    static func recentAddTimes() -> [Date] {
        sharedDefaults?.array(forKey: recentAddTimesKey) as? [Date] ?? []
    }

    /// Check if we can add a new entry (rate limiting)
    static func canAddEntry() -> (allowed: Bool, message: String?) {
        if let wait = burstWait(addTimes: recentAddTimes()) {
            return (false, burstMessage(wait: wait))
        }
        return (true, nil)
    }

    /// Record that an entry was just added
    static func recordEntryAdded() {
        let now = Date()
        var times = recentAddTimes().filter { now.timeIntervalSince($0) < burstWindow }
        times.append(now)
        sharedDefaults?.set(Array(times.suffix(burstLimit * 2)), forKey: recentAddTimesKey)
    }

    // MARK: - User Preferences

    static func getDefaultBrand() -> BeverageBrand {
        guard let defaults = sharedDefaults,
              let savedValue = defaults.string(forKey: defaultBrandKey),
              let brand = BeverageBrand(rawValue: savedValue) else {
            return .dietCoke
        }
        return brand
    }

    // MARK: - Read Data for Widgets

    /// Entries that count toward stats and streaks (Regular Coke doesn't).
    static func getCountedEntries() -> [DrinkEntry] {
        getEntries().filter { $0.brand.countsTowardStats }
    }

    static func getEntries() -> [DrinkEntry] {
        accessQueue.sync {
            guard let defaults = sharedDefaults,
                  let data = defaults.data(forKey: entriesKey) else {
                return []
            }

            do {
                return try JSONDecoder().decode([DrinkEntry].self, from: data)
            } catch {
                Logger(subsystem: Bundle.main.bundleIdentifier ?? "co.brevinb.fridgecig", category: "Store").error("SharedDataManager: Failed to decode entries: \(error.localizedDescription)")
                return []
            }
        }
    }

    static func getTodayEntries() -> [DrinkEntry] {
        getCountedEntries().filter { Calendar.current.isDateInToday($0.timestamp) }
    }

    static func getTodayCount() -> Int {
        getTodayEntries().count
    }

    static func getTodayOunces() -> Double {
        getTodayEntries().reduce(0) { $0 + $1.ounces }
    }

    static func getStreak() -> Int {
        let entries = getCountedEntries()
        guard !entries.isEmpty else { return 0 }

        let frozenDates = Set(sharedDefaults?.stringArray(forKey: "usedFreezeDates") ?? [])
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var streak = 0
        var checkDate = today

        while true {
            let hasEntry = entries.contains { entry in
                calendar.isDate(entry.timestamp, inSameDayAs: checkDate)
            }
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

    static func getThisWeekCount() -> Int {
        getCountedEntries().filter { entry in
            Calendar.current.isDate(entry.timestamp, equalTo: Date(), toGranularity: .weekOfYear)
        }.count
    }

    static func getLast7DaysData() -> [(date: Date, count: Int, ounces: Double)] {
        let entries = getCountedEntries()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        return (0..<7).compactMap { dayOffset in
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else {
                return nil
            }
            let dayEntries = entries.filter { calendar.isDate($0.timestamp, inSameDayAs: date) }
            return (date: date, count: dayEntries.count, ounces: dayEntries.reduce(0) { $0 + $1.ounces })
        }.reversed()
    }

    // MARK: - Graph Widget Helpers

    /// Get the maximum count from the last 7 days for scaling
    static func getLast7DaysMaxCount() -> Int {
        let data = getLast7DaysData()
        return data.map { $0.count }.max() ?? 1
    }

    /// Get the maximum ounces from the last 7 days for scaling
    static func getLast7DaysMaxOunces() -> Double {
        let data = getLast7DaysData()
        return data.map { $0.ounces }.max() ?? 1.0
    }

    /// Get totals for the last 7 days
    static func getLast7DaysTotals() -> (count: Int, ounces: Double) {
        let data = getLast7DaysData()
        let totalCount = data.reduce(0) { $0 + $1.count }
        let totalOunces = data.reduce(0) { $0 + $1.ounces }
        return (count: totalCount, ounces: totalOunces)
    }

    // MARK: - Streak Widget Helpers

    /// Milestone thresholds for streak achievements
    static let streakMilestones = [7, 14, 30, 60, 90, 100, 180, 365]

    /// Get current streak milestone information
    static func getStreakMilestoneInfo() -> (current: Int, next: Int, progress: Double) {
        let streak = getStreak()

        // Find the next milestone
        let nextMilestone = streakMilestones.first { $0 > streak } ?? (streak + 30)

        // Find the previous milestone (or 0 if none)
        let previousMilestone = streakMilestones.reversed().first { $0 <= streak } ?? 0

        // Calculate progress towards next milestone
        let range = nextMilestone - previousMilestone
        let progress = range > 0 ? Double(streak - previousMilestone) / Double(range) : 1.0

        return (current: streak, next: nextMilestone, progress: min(progress, 1.0))
    }

    /// Check if current streak is exactly on a milestone
    static func isOnMilestone() -> Bool {
        let streak = getStreak()
        return streakMilestones.contains(streak)
    }

    /// Get encouragement text based on streak progress
    static func getStreakEncouragement() -> String {
        let info = getStreakMilestoneInfo()
        let daysToGo = info.next - info.current

        if daysToGo <= 1 {
            return "Almost there!"
        } else if daysToGo <= 3 {
            return "So close!"
        } else if daysToGo <= 7 {
            return "Keep it up!"
        } else {
            return "\(daysToGo) days to go"
        }
    }

    // MARK: - Social Data (for widgets)

    private static let friendStatsKey = "WidgetFriendStats"

    struct FriendStat: Codable {
        let name: String
        let streak: Int
        let allTimeDrinks: Int
    }

    static func saveFriendStats(_ stats: [FriendStat]) {
        guard let defaults = sharedDefaults,
              let data = try? JSONEncoder().encode(stats) else { return }
        defaults.set(data, forKey: friendStatsKey)
    }

    static func getFriendStats() -> [FriendStat] {
        guard let defaults = sharedDefaults,
              let data = defaults.data(forKey: friendStatsKey),
              let stats = try? JSONDecoder().decode([FriendStat].self, from: data) else {
            return []
        }
        return stats
    }

    static func getFriendCount() -> Int {
        getFriendStats().count
    }

    static func getTopFriendStreak() -> (name: String, streak: Int)? {
        guard let top = getFriendStats().max(by: { $0.streak < $1.streak }),
              top.streak > 0 else { return nil }
        return (top.name, top.streak)
    }

    // MARK: - Average Calculations

    /// Get average daily count over the last 30 days
    static func getAverageDailyCount() -> Double {
        let entries = getCountedEntries()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        guard let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: today) else {
            return 0
        }

        let recentEntries = entries.filter { $0.timestamp >= thirtyDaysAgo }
        let daysWithEntries = Set(recentEntries.map { calendar.startOfDay(for: $0.timestamp) })

        guard !daysWithEntries.isEmpty else { return 0 }

        return Double(recentEntries.count) / Double(min(30, daysWithEntries.count))
    }

    /// Get average daily ounces over the last 30 days
    static func getAverageDailyOunces() -> Double {
        let entries = getCountedEntries()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        guard let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: today) else {
            return 0
        }

        let recentEntries = entries.filter { $0.timestamp >= thirtyDaysAgo }
        let daysWithEntries = Set(recentEntries.map { calendar.startOfDay(for: $0.timestamp) })

        guard !daysWithEntries.isEmpty else { return 0 }

        let totalOunces = recentEntries.reduce(0) { $0 + $1.ounces }
        return totalOunces / Double(min(30, daysWithEntries.count))
    }
}
