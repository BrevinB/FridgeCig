#if DEBUG
import Foundation

/// A believable year of entries for previewing Wrapped without touching the real store.
enum WrappedSampleData {
    /// - Parameters:
    ///   - zeroPercent: share of drinks logged as Coke Zero.
    ///   - hours: hours of day to draw timestamps from.
    static func entries(
        year: Int = 2026,
        through end: Date? = nil,
        seed: UInt64 = 2026,
        zeroPercent: Int = 12,
        hours: [Int] = [7, 8, 10, 11, 12, 13, 14, 15, 15, 15, 16, 16, 17, 19, 20, 21, 22]
    ) -> [DrinkEntry] {
        var rng = SeededGenerator(seed: seed)
        let calendar = Calendar.current
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let yearEnd = calendar.date(byAdding: .year, value: 1, to: start) else { return [] }
        let stop = min(end ?? yearEnd, yearEnd)

        let weightedTypes: [(DrinkType, Int)] = [
            (.regularCan, 40), (.miniCan, 14), (.fountainLarge, 10), (.mcdonaldsLarge, 9),
            (.bottle20oz, 8), (.tallCan, 6), (.chickfilaMedium, 5), (.glassWithIce, 4), (.cafeFreestyle, 2)
        ]
        let editions: [SpecialEdition] = [.holidayCreamyVanilla, .orangeCream, .america250, .cherryVanilla, .fifa2026, .dietCherry]

        func pickType() -> DrinkType {
            let total = weightedTypes.reduce(0) { $0 + $1.1 }
            var roll = Int.random(in: 0..<total, using: &rng)
            for (type, weight) in weightedTypes {
                if roll < weight { return type }
                roll -= weight
            }
            return .regularCan
        }

        var result: [DrinkEntry] = []
        var day = start
        while day < stop {
            let month = calendar.component(.month, from: day)
            // Summer is peak season; skip ~8% of days so the streak story has breaks.
            let skip = Int.random(in: 0..<100, using: &rng) < 8
            if !skip {
                let base = (6...8).contains(month) ? 3 : 2
                let count = max(1, base + Int.random(in: -1...2, using: &rng))
                for _ in 0..<count {
                    var c = calendar.dateComponents([.year, .month, .day], from: day)
                    c.hour = hours.randomElement(using: &rng)
                    c.minute = Int.random(in: 0...59, using: &rng)
                    guard let ts = calendar.date(from: c), ts < stop else { continue }
                    let type = pickType()
                    let edition: SpecialEdition? = Int.random(in: 0..<100, using: &rng) < 6
                        ? editions.randomElement(using: &rng) : nil
                    let rating: DrinkRating? = Int.random(in: 0..<100, using: &rng) < 30
                        ? [.decent, .crisp, .crisp, .crisp, .transcendent].randomElement(using: &rng) : nil
                    let brand: BeverageBrand = Int.random(in: 0..<100, using: &rng) < zeroPercent ? .cokeZero : .dietCoke
                    result.append(DrinkEntry(
                        type: edition == .america250 ? .miniCan : type,
                        brand: brand,
                        timestamp: ts,
                        specialEdition: edition,
                        rating: rating,
                        createdAt: ts
                    ))
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result.sorted { $0.timestamp > $1.timestamp }
    }

    static func make(year: Int = 2026) -> YearWrapped {
        let calendar = Calendar.current
        let badges = BadgeDefinitions.all.prefix(9).enumerated().map { i, badge in
            var b = badge
            b.unlockedAt = calendar.date(from: DateComponents(year: year, month: 1 + i, day: 12))
            return b
        }
        let states = ["TX", "CA", "NY", "GA", "OH", "FL", "WA"].enumerated().reduce(into: [String: Date]()) { dict, pair in
            dict[pair.element] = calendar.date(from: DateComponents(year: year, month: 6 + pair.offset % 5, day: 4))
        }
        return WrappedCalculator.make(
            year: year,
            entries: entries(year: year),
            badges: Array(badges),
            stateCanDates: states
        )
    }
}

/// Debug switch: while a profile is on, Wrapped (Home/Stats card, deep link) reads
/// this fake year instead of the real stores. Nothing is written to DrinkStore,
/// so no fake drinks reach CloudKit, widgets or the Watch.
enum WrappedDebugProfile: String, CaseIterable, Identifiable {
    case off, superfan, casual, mixedBrands, nightOwl

    static let storageKey = "WrappedDebugProfile"
    static var current: WrappedDebugProfile {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .off
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "Off (my real data)"
        case .superfan: "Superfan: every slide"
        case .casual: "Casual: ~30 drinks"
        case .mixedBrands: "Mixed brands: half Coke Zero"
        case .nightOwl: "Night owl"
        }
    }

    /// Fake Wrapped for `year`, or nil when off. Entries stop at `now` so the
    /// "so far" wording and partial-month bars match what users will see.
    func wrapped(year: Int, now: Date = Date()) -> YearWrapped? {
        let calendar = Calendar.current
        var entries: [DrinkEntry]
        var badgeCount = 9
        var states = ["TX", "CA", "NY", "GA", "OH", "FL", "WA"]

        switch self {
        case .off:
            return nil
        case .superfan:
            entries = WrappedSampleData.entries(year: year, through: now)
        case .casual:
            // Thin the superfan year down to roughly one drink every 10 days.
            entries = WrappedSampleData.entries(year: year, through: now, seed: 7)
                .enumerated().filter { $0.offset % 28 == 0 }.map(\.element)
            badgeCount = 2
            states = []
        case .mixedBrands:
            entries = WrappedSampleData.entries(year: year, through: now, seed: 11, zeroPercent: 50)
            badgeCount = 5
            states = ["TX"]
        case .nightOwl:
            entries = WrappedSampleData.entries(year: year, through: now, seed: 23, hours: [20, 21, 22, 22, 23, 23, 0, 1, 13])
            badgeCount = 4
            states = []
        }

        let badges = BadgeDefinitions.all.prefix(badgeCount).enumerated().map { i, badge in
            var b = badge
            b.unlockedAt = calendar.date(from: DateComponents(year: year, month: 1 + i, day: 12))
            return b
        }
        let stateDates = states.enumerated().reduce(into: [String: Date]()) { dict, pair in
            dict[pair.element] = calendar.date(from: DateComponents(year: year, month: 6 + pair.offset % 5, day: 4))
        }
        return WrappedCalculator.make(year: year, entries: entries, badges: Array(badges), stateCanDates: stateDates, now: now)
    }
}

/// SplitMix64, so the preview data is identical every run.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
#endif
