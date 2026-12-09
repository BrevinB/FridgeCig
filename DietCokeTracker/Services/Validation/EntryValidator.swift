import Foundation

/// Centralized validation logic for drink entries to prevent abuse
struct EntryValidator {

    // MARK: - Configuration

    /// Maximum ounces per single entry (1 gallon)
    static let maxOuncesPerEntry: Double = 128

    /// Minimum ounces per entry
    static let minOuncesPerEntry: Double = 1

    /// Maximum ounces allowed per day
    static let maxOuncesPerDay: Double = 500

    /// How far back a new drink can be dated (catching up on a few days).
    /// Existing drinks can still be edited to any past date.
    static let maxDaysInPast: Int = 7

    /// Maximum minutes in future for timestamp
    static let maxMinutesInFuture: Int = 5

    /// Same drink added again within this many seconds is treated as an accidental double tap.
    static let duplicateWindowSeconds: TimeInterval = 5

    // MARK: - Validation Result

    struct ValidationResult {
        let isValid: Bool
        let errorMessage: String?
        /// Alert title. "Slow Down!" only fits the rate-limit check.
        var errorTitle: String = "Can't Add Drink"

        static func valid() -> ValidationResult {
            ValidationResult(isValid: true, errorMessage: nil)
        }

        static func invalid(_ message: String, title: String = "Can't Add Drink") -> ValidationResult {
            ValidationResult(isValid: false, errorMessage: message, errorTitle: title)
        }
    }

    // MARK: - Rate Limiting

    /// Allows a burst of drinks (see `SharedDataManager.burstLimit`), then asks for a short wait.
    /// - Parameter recentAddTimes: when recent drinks were added (not their drink times).
    static func canAddEntry(
        recentAddTimes: [Date],
        now: Date = Date()
    ) -> ValidationResult {
        if let wait = SharedDataManager.burstWait(addTimes: recentAddTimes, now: now) {
            return .invalid(SharedDataManager.burstMessage(wait: wait), title: "Slow Down!")
        }
        return .valid()
    }

    // MARK: - Timestamp Validation

    /// Validate that a timestamp is within acceptable bounds
    static func validateTimestamp(_ date: Date, now: Date = Date()) -> ValidationResult {
        let maxFutureDate = now.addingTimeInterval(TimeInterval(maxMinutesInFuture * 60))
        let maxPastDate = now.addingTimeInterval(TimeInterval(-maxDaysInPast * 86400))

        if date > maxFutureDate {
            return .invalid("Drinks can't be added in the future.")
        }

        if date < maxPastDate {
            return .invalid("New drinks can be dated up to \(maxDaysInPast) days back.")
        }

        return .valid()
    }

    // MARK: - Ounces Validation

    /// Validate custom ounces amount
    static func validateOunces(_ ounces: Double) -> ValidationResult {
        if ounces < minOuncesPerEntry {
            return .invalid("Minimum \(Volume.drink(minOuncesPerEntry)) per entry")
        }

        if ounces > maxOuncesPerEntry {
            return .invalid("Maximum \(Volume.drink(maxOuncesPerEntry)) per entry")
        }

        return .valid()
    }

    /// Check if adding more ounces would exceed daily limit
    static func validateDailyOunces(currentDailyOunces: Double, newOunces: Double) -> ValidationResult {
        let total = currentDailyOunces + newOunces
        if total > maxOuncesPerDay {
            let remaining = maxOuncesPerDay - currentDailyOunces
            if remaining <= 0 {
                return .invalid("Daily limit of \(Volume.day(maxOuncesPerDay)) reached")
            }
            return .invalid("Adding \(Volume.drink(newOunces)) would exceed daily limit. Max \(Volume.day(remaining)) remaining.")
        }
        return .valid()
    }

    // MARK: - Duplicate Detection

    /// Catches an accidental double tap: the same drink added again within a few seconds.
    /// Uses when entries were added (`createdAt`), so logging several identical drinks
    /// while catching up is fine.
    static func isDuplicate(
        ounces: Double,
        type: DrinkType,
        existingEntries: [DrinkEntry],
        now: Date = Date()
    ) -> ValidationResult {
        let windowStart = now.addingTimeInterval(-duplicateWindowSeconds)
        let doubleTap = existingEntries.contains { entry in
            entry.createdAt >= windowStart && entry.createdAt <= now
                && entry.type == type && entry.ounces == ounces
        }
        if doubleTap {
            return .invalid("You just added this drink. Had another? Add it again in a few seconds.", title: "Already Added")
        }
        return .valid()
    }

    // MARK: - Pattern Detection (for leaderboard)

    /// Detect suspicious patterns that might indicate abuse
    static func detectSuspiciousPatterns(entries: [DrinkEntry]) -> SuspiciousPatternResult {
        var flags: [String] = []

        let now = Date()
        let last24h = entries.filter {
            $0.timestamp > now.addingTimeInterval(-86400)
        }

        // Flag 1: Too many entries in 24 hours
        if last24h.count > 20 {
            flags.append("High entry volume (\(last24h.count) in 24h)")
        }

        // Flag 2: Too many ounces in 24 hours
        let dailyOunces = last24h.reduce(0.0) { $0 + $1.ounces }
        if dailyOunces > 300 {
            flags.append("High ounces (\(Int(dailyOunces)) oz in 24h)")
        }

        // Flag 3: Entries with unrealistic ounces
        let highOunceEntries = entries.filter { $0.ounces > 100 }
        if highOunceEntries.count > 5 {
            flags.append("Multiple high-oz entries (\(highOunceEntries.count))")
        }

        // Flag 4: Rapid-fire entries (multiple entries within 1 minute)
        let rapidEntries = findRapidFireEntries(entries)
        if rapidEntries > 3 {
            flags.append("Rapid-fire entries detected")
        }

        // Flag 5: Unusual time distribution (all entries at same time)
        if hasUnusualTimeDistribution(entries) {
            flags.append("Unusual entry timing")
        }

        return SuspiciousPatternResult(
            isSuspicious: !flags.isEmpty,
            flags: flags,
            confidenceScore: calculateConfidenceScore(flags.count, entryCount: entries.count)
        )
    }

    private static func findRapidFireEntries(_ entries: [DrinkEntry]) -> Int {
        guard entries.count > 1 else { return 0 }

        let sorted = entries.sorted { $0.timestamp < $1.timestamp }
        var rapidCount = 0

        for i in 1..<sorted.count {
            let timeDiff = sorted[i].timestamp.timeIntervalSince(sorted[i-1].timestamp)
            if timeDiff < 60 { // Less than 1 minute apart
                rapidCount += 1
            }
        }

        return rapidCount
    }

    private static func hasUnusualTimeDistribution(_ entries: [DrinkEntry]) -> Bool {
        guard entries.count >= 10 else { return false }

        let calendar = Calendar.current
        let hours = entries.map { calendar.component(.hour, from: $0.timestamp) }

        // Check if more than 80% of entries are in the same hour
        let hourCounts = Dictionary(grouping: hours) { $0 }.mapValues { $0.count }
        let maxCount = hourCounts.values.max() ?? 0

        return Double(maxCount) / Double(entries.count) > 0.8
    }

    private static func calculateConfidenceScore(_ flagCount: Int, entryCount: Int) -> Double {
        // More flags = higher confidence it's abuse
        // But also consider entry count (new users might trigger some flags legitimately)
        let baseScore = Double(flagCount) * 0.25
        let adjustment = entryCount > 50 ? 0.1 : 0 // Higher bar for established users
        return min(1.0, baseScore + adjustment)
    }
}

// MARK: - Supporting Types

struct SuspiciousPatternResult {
    let isSuspicious: Bool
    let flags: [String]
    let confidenceScore: Double // 0.0 to 1.0, higher = more confident it's abuse

    var description: String {
        if isSuspicious {
            return "Suspicious: " + flags.joined(separator: ", ")
        }
        return "Normal activity"
    }
}
