import Foundation
import SwiftUI

// MARK: - Year Wrapped

/// A year of drinking, boiled down to the stats FridgeCig Wrapped shows.
/// Built by `WrappedCalculator`; plain data so it can be previewed with samples.
struct YearWrapped: Equatable {
    struct TypeCount: Equatable, Identifiable {
        let type: DrinkType
        let count: Int
        var id: String { type.rawValue }
    }

    struct BrandCount: Equatable, Identifiable {
        let brand: BeverageBrand
        let count: Int
        var id: String { brand.rawValue }
    }

    struct EditionCount: Equatable, Identifiable {
        let edition: SpecialEdition
        let count: Int
        var id: String { edition.rawValue }
    }

    struct DayRecord: Equatable {
        let date: Date
        let count: Int
        let ounces: Double
    }

    struct StreakRun: Equatable {
        let length: Int
        let start: Date
        let end: Date
    }

    let year: Int
    /// False while the year is still running (Wrapped opens in December).
    let isComplete: Bool

    let totalDrinks: Int
    let totalOunces: Double
    let caffeineMg: Double

    let daysLogged: Int
    /// Days from Jan 1 through the last day covered (Dec 31, or today).
    let daysInPeriod: Int
    let longestStreak: StreakRun?

    /// Every drink type logged, most-logged first.
    let types: [TypeCount]
    /// Every brand logged, most-logged first.
    let brands: [BrandCount]
    /// 12 entries, January first.
    let monthlyCounts: [Int]
    /// 7 entries, Sunday first (matches `Calendar.weekday - 1`).
    let weekdayCounts: [Int]
    /// 24 entries, midnight first.
    let hourCounts: [Int]

    let biggestDay: DayRecord?
    let firstDrinkDate: Date?

    let specialEditions: [EditionCount]
    /// America 250 state codes collected this year, alphabetical.
    let statesCollected: [String]

    let ratedCount: Int
    let averageRating: Double?
    let mostCommonRating: DrinkRating?
    let transcendentCount: Int
    let photoCount: Int

    /// Badges unlocked this year, rarest first.
    let badgesEarned: [Badge]

    let persona: WrappedPersona
}

// MARK: - Derived values

extension YearWrapped: Identifiable {
    var id: Int { year }

    var cansEquivalent: Int { Int((totalOunces / 12).rounded()) }
    var gallons: Double { totalOunces / 128 }
    var twoLiterEquivalent: Int { Int((totalOunces / 67.6).rounded()) }
    /// A 40-gallon bathtub.
    var bathtubs: Double { gallons / 40 }
    /// An 8oz cup of coffee is ~95mg.
    var coffeeCupsEquivalent: Int { Int((caffeineMg / 95).rounded()) }

    var topType: TypeCount? { types.first }
    var topBrand: BrandCount? { brands.first }

    var averagePerLoggedDay: Double {
        daysLogged > 0 ? Double(totalDrinks) / Double(daysLogged) : 0
    }

    var daysLoggedFraction: Double {
        daysInPeriod > 0 ? Double(daysLogged) / Double(daysInPeriod) : 0
    }

    var peakMonthIndex: Int? {
        guard let max = monthlyCounts.max(), max > 0 else { return nil }
        return monthlyCounts.firstIndex(of: max)
    }

    var peakMonthName: String? {
        peakMonthIndex.map { Calendar.current.monthSymbols[$0] }
    }

    var favoriteWeekdayIndex: Int? {
        guard let max = weekdayCounts.max(), max > 0 else { return nil }
        return weekdayCounts.firstIndex(of: max)
    }

    /// "Fridays"
    var favoriteWeekdayName: String? {
        favoriteWeekdayIndex.map { Calendar.current.weekdaySymbols[$0] + "s" }
    }

    var peakHour: Int? {
        guard let max = hourCounts.max(), max > 0 else { return nil }
        return hourCounts.firstIndex(of: max)
    }

    /// "3 PM"
    var peakHourText: String? {
        guard let hour = peakHour else { return nil }
        var components = DateComponents()
        components.hour = hour
        guard let date = Calendar.current.date(from: components) else { return nil }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("j")
        return formatter.string(from: date)
    }

    /// "Diet Coke" — the drink this person actually drank most.
    var drinkName: String { topBrand?.brand.rawValue ?? BeverageBrand.dietCoke.rawValue }

    /// "DCs" / "CZs" for tight spots.
    var drinkShortPlural: String { (topBrand?.brand.shortName ?? "DC") + "s" }

    /// "Diet Cokes" when one brand dominates, otherwise the honest "drinks".
    var totalNoun: String {
        guard let top = topBrand, totalDrinks > 0,
              Double(top.count) / Double(totalDrinks) >= 0.9 else { return "drinks" }
        return top.brand.rawValue + "s"
    }

    var periodLabel: String { isComplete ? "in \(year)" : "so far in \(year)" }
}

// MARK: - Persona

enum WrappedPersona: String, CaseIterable, Equatable {
    case unbroken
    case collector
    case fountainConnoisseur
    case loyalist
    case nightOwl
    case morningPerson
    case afternoonRitualist
    case explorer
    case steadySipper

    var title: String {
        switch self {
        case .unbroken: return "The Unbroken"
        case .collector: return "The Collector"
        case .fountainConnoisseur: return "The Fountain Connoisseur"
        case .loyalist: return "The Loyalist"
        case .nightOwl: return "The Night Owl"
        case .morningPerson: return "The Breakfast Club"
        case .afternoonRitualist: return "The 3PM Ritualist"
        case .explorer: return "The Explorer"
        case .steadySipper: return "The Steady Sipper"
        }
    }

    var tagline: String {
        switch self {
        case .unbroken: return "Rain or shine, you showed up. The streak is the lifestyle."
        case .collector: return "Limited editions, state cans, new flavors. If it dropped, you found it."
        case .fountainConnoisseur: return "Fountain over everything. You know which machines hit."
        case .loyalist: return "You found your format and never looked back."
        case .nightOwl: return "Late-night cans hit different, and you know it."
        case .morningPerson: return "Coffee who? Your day starts with a crack and a fizz."
        case .afternoonRitualist: return "When the afternoon slump comes, you're already reaching for the fridge."
        case .explorer: return "Cans, bottles, fountains, freestyle. You've tried them all."
        case .steadySipper: return "No drama, no excess. Just a reliable, crisp, well-earned habit."
        }
    }

    var icon: String {
        switch self {
        case .unbroken: return "flame.fill"
        case .collector: return "square.grid.3x3.fill"
        case .fountainConnoisseur: return "cup.and.saucer.fill"
        case .loyalist: return "heart.fill"
        case .nightOwl: return "moon.stars.fill"
        case .morningPerson: return "sunrise.fill"
        case .afternoonRitualist: return "clock.fill"
        case .explorer: return "safari.fill"
        case .steadySipper: return "drop.fill"
        }
    }
}

// MARK: - Calculator

enum WrappedCalculator {
    /// Caffeine per fluid ounce: Diet Coke 46mg / 12oz, Coke Zero 34mg / 12oz.
    static func caffeinePerOunce(_ brand: BeverageBrand) -> Double {
        switch brand {
        case .dietCoke: return 46.0 / 12.0
        case .cokeZero: return 34.0 / 12.0
        case .dietCokeCaffeineFree, .cokeZeroCaffeineFree: return 0
        }
    }

    /// - Parameters:
    ///   - entries: all entries; anything outside `year` is ignored.
    ///   - badges: earned badges with unlock dates.
    ///   - stateCanDates: state code → collection date.
    ///   - frozenDates: streak-freeze days as `yyyy-MM-dd`, counted as part of a streak.
    static func make(
        year: Int,
        entries: [DrinkEntry],
        badges: [Badge] = [],
        stateCanDates: [String: Date] = [:],
        frozenDates: Set<String> = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> YearWrapped {
        let yearStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
        let nextYearStart = calendar.date(byAdding: .year, value: 1, to: yearStart) ?? now
        let isComplete = now >= nextYearStart
        let periodEnd = min(now, nextYearStart)

        let inYear: (Date) -> Bool = { $0 >= yearStart && $0 < periodEnd }
        let yearEntries = entries.filter { inYear($0.timestamp) }

        // Totals
        let totalOunces = yearEntries.reduce(0) { $0 + $1.ounces }
        let caffeine = yearEntries.reduce(0) { $0 + $1.ounces * caffeinePerOunce($1.brand) }

        // Days
        let byDay = Dictionary(grouping: yearEntries) { calendar.startOfDay(for: $0.timestamp) }
        let lastDay = calendar.startOfDay(for: periodEnd == nextYearStart
            ? calendar.date(byAdding: .day, value: -1, to: nextYearStart) ?? periodEnd
            : periodEnd)
        let daysInPeriod = (calendar.dateComponents([.day], from: yearStart, to: lastDay).day ?? 0) + 1

        let biggestDay = byDay
            .map { YearWrapped.DayRecord(date: $0.key, count: $0.value.count, ounces: $0.value.reduce(0) { $0 + $1.ounces }) }
            .max { ($0.count, $0.ounces, $1.date) < ($1.count, $1.ounces, $0.date) }

        let longestStreak = longestRun(
            loggedDays: Set(byDay.keys),
            frozenDates: frozenDates,
            from: yearStart,
            through: lastDay,
            calendar: calendar
        )

        // Breakdowns
        let types = Dictionary(grouping: yearEntries, by: \.type)
            .map { YearWrapped.TypeCount(type: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $1.type.rawValue) > ($1.count, $0.type.rawValue) }

        let brands = Dictionary(grouping: yearEntries, by: \.brand)
            .map { YearWrapped.BrandCount(brand: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $1.brand.rawValue) > ($1.count, $0.brand.rawValue) }

        var monthly = Array(repeating: 0, count: 12)
        var weekday = Array(repeating: 0, count: 7)
        var hourly = Array(repeating: 0, count: 24)
        for entry in yearEntries {
            let c = calendar.dateComponents([.month, .weekday, .hour], from: entry.timestamp)
            if let m = c.month { monthly[m - 1] += 1 }
            if let w = c.weekday { weekday[w - 1] += 1 }
            if let h = c.hour { hourly[h] += 1 }
        }

        let editions = Dictionary(grouping: yearEntries.compactMap(\.specialEdition), by: { $0 })
            .map { YearWrapped.EditionCount(edition: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $1.edition.rawValue) > ($1.count, $0.edition.rawValue) }

        let states = stateCanDates
            .filter { inYear($0.value) }
            .map(\.key)
            .sorted()

        // Ratings
        let ratings = yearEntries.compactMap(\.rating)
        let averageRating = ratings.isEmpty ? nil : Double(ratings.reduce(0) { $0 + $1.rawValue }) / Double(ratings.count)
        let mostCommonRating = Dictionary(grouping: ratings, by: { $0 })
            .max { ($0.value.count, $0.key.rawValue) < ($1.value.count, $1.key.rawValue) }?
            .key

        let yearBadges = badges
            .filter { $0.unlockedAt.map(inYear) ?? false }
            .sorted {
                let r0 = BadgeRarity.allCases.firstIndex(of: $0.rarity) ?? 0
                let r1 = BadgeRarity.allCases.firstIndex(of: $1.rarity) ?? 0
                return (r0, $0.unlockedAt ?? .distantPast) > (r1, $1.unlockedAt ?? .distantPast)
            }

        let persona = choosePersona(
            total: yearEntries.count,
            daysLoggedFraction: daysInPeriod > 0 ? Double(byDay.count) / Double(daysInPeriod) : 0,
            longestStreak: longestStreak?.length ?? 0,
            editionCount: editions.count,
            stateCount: states.count,
            types: types,
            hourly: hourly
        )

        return YearWrapped(
            year: year,
            isComplete: isComplete,
            totalDrinks: yearEntries.count,
            totalOunces: totalOunces,
            caffeineMg: caffeine,
            daysLogged: byDay.count,
            daysInPeriod: max(daysInPeriod, 1),
            longestStreak: longestStreak,
            types: types,
            brands: brands,
            monthlyCounts: monthly,
            weekdayCounts: weekday,
            hourCounts: hourly,
            biggestDay: biggestDay,
            firstDrinkDate: yearEntries.map(\.timestamp).min(),
            specialEditions: editions,
            statesCollected: states,
            ratedCount: ratings.count,
            averageRating: averageRating,
            mostCommonRating: mostCommonRating,
            transcendentCount: ratings.filter { $0 == .transcendent }.count,
            photoCount: yearEntries.filter(\.hasPhoto).count,
            badgesEarned: yearBadges,
            persona: persona
        )
    }

    // MARK: Streak

    static func longestRun(
        loggedDays: Set<Date>,
        frozenDates: Set<String>,
        from start: Date,
        through end: Date,
        calendar: Calendar
    ) -> YearWrapped.StreakRun? {
        guard !loggedDays.isEmpty else { return nil }

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"

        var best: YearWrapped.StreakRun?
        var runStart: Date?
        var runLength = 0
        var day = calendar.startOfDay(for: start)

        while day <= end {
            let counts = loggedDays.contains(day) || frozenDates.contains(formatter.string(from: day))
            if counts {
                if runStart == nil { runStart = day }
                runLength += 1
                if runLength > (best?.length ?? 0), let s = runStart {
                    best = .init(length: runLength, start: s, end: day)
                }
            } else {
                runStart = nil
                runLength = 0
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return best
    }

    // MARK: Persona

    static func choosePersona(
        total: Int,
        daysLoggedFraction: Double,
        longestStreak: Int,
        editionCount: Int,
        stateCount: Int,
        types: [YearWrapped.TypeCount],
        hourly: [Int]
    ) -> WrappedPersona {
        guard total > 0 else { return .steadySipper }
        let t = Double(total)

        func share(_ hours: [Int]) -> Double {
            Double(hours.reduce(0) { $0 + hourly[$1] }) / t
        }

        let fountainShare = Double(types
            .filter { [.fountain, .mcdonalds, .chickfila].contains($0.type.category) }
            .reduce(0) { $0 + $1.count }) / t
        let topShare = Double(types.first?.count ?? 0) / t

        if longestStreak >= 100 || daysLoggedFraction >= 0.85 { return .unbroken }
        if editionCount >= 5 || stateCount >= 10 { return .collector }
        if fountainShare >= 0.5 { return .fountainConnoisseur }
        if topShare >= 0.7 { return .loyalist }
        if share([21, 22, 23, 0, 1, 2, 3, 4]) >= 0.3 { return .nightOwl }
        if share([5, 6, 7, 8, 9, 10]) >= 0.35 { return .morningPerson }
        if share([14, 15, 16, 17]) >= 0.35 { return .afternoonRitualist }
        if types.count >= 6 { return .explorer }
        return .steadySipper
    }
}

// MARK: - Availability

enum WrappedAvailability {
    /// Fewer drinks than this and the story would be mostly empty slides.
    static let minimumDrinks = 10

    /// Wrapped for a year opens Dec 1 and stays up through January.
    static func year(for now: Date = Date(), calendar: Calendar = .current) -> Int? {
        let c = calendar.dateComponents([.year, .month], from: now)
        guard let year = c.year, let month = c.month else { return nil }
        switch month {
        case 12: return year
        case 1: return year - 1
        default: return nil
        }
    }

    /// Runs on every Home render, so compare dates rather than calling Calendar per entry.
    static func drinkCount(in year: Int, entries: [DrinkEntry], calendar: Calendar = .current) -> Int {
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let end = calendar.date(byAdding: .year, value: 1, to: start) else { return 0 }
        return entries.reduce(0) { $0 + ($1.timestamp >= start && $1.timestamp < end ? 1 : 0) }
    }

    private static func seenKey(_ year: Int) -> String { "WrappedSeen-\(year)" }

    static func hasSeen(_ year: Int) -> Bool {
        UserDefaults.standard.bool(forKey: seenKey(year))
    }

    static func markSeen(_ year: Int) {
        UserDefaults.standard.set(true, forKey: seenKey(year))
    }

    // Reached the summary slide: a good moment to ask for a rating.
    private static func finishedKey(_ year: Int) -> String { "WrappedFinished-\(year)" }

    static func hasFinished(_ year: Int) -> Bool {
        UserDefaults.standard.bool(forKey: finishedKey(year))
    }

    static func markFinished(_ year: Int) {
        UserDefaults.standard.set(true, forKey: finishedKey(year))
    }

    // Set while the locked card is showing, so reaching the minimum can be celebrated once.
    private static func lockedKey(_ year: Int) -> String { "WrappedWasLocked-\(year)" }

    static func wasLocked(_ year: Int) -> Bool {
        UserDefaults.standard.bool(forKey: lockedKey(year))
    }

    static func setWasLocked(_ year: Int, _ value: Bool) {
        UserDefaults.standard.set(value, forKey: lockedKey(year))
    }

    /// Wrapped for `year` can still be unlocked by logging: true only during its own December.
    static func canStillUnlock(_ year: Int, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        calendar.component(.year, from: now) == year
    }

    #if DEBUG
    static func resetSeen(_ year: Int) {
        UserDefaults.standard.removeObject(forKey: seenKey(year))
        UserDefaults.standard.removeObject(forKey: finishedKey(year))
        UserDefaults.standard.removeObject(forKey: lockedKey(year))
    }
    #endif
}
