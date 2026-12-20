import Foundation
import Combine

/// Default prices per drink type, set by the person. A drink without its own
/// price costs its type's default, so spending works for past drinks too.
@MainActor
final class PriceBook: ObservableObject {
    static let shared = PriceBook()
    private static let storageKey = "drinkTypePrices"

    @Published private(set) var prices: [DrinkType: Double]

    private init() {
        let raw = UserDefaults(suiteName: SharedDataManager.appGroupID)?
            .dictionary(forKey: Self.storageKey) as? [String: Double] ?? [:]
        prices = Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in
            DrinkType(rawValue: key).map { ($0, value) }
        })
    }

    var hasAnyPrice: Bool { !prices.isEmpty }

    func price(for type: DrinkType) -> Double? { prices[type] }

    func setPrice(_ price: Double?, for type: DrinkType) {
        if let price, price > 0 { prices[type] = price } else { prices[type] = nil }
        let raw = Dictionary(uniqueKeysWithValues: prices.map { ($0.key.rawValue, $0.value) })
        UserDefaults(suiteName: SharedDataManager.appGroupID)?.set(raw, forKey: Self.storageKey)
    }

    /// What a drink cost: its own price, else its type's default, else unknown.
    func cost(of entry: DrinkEntry) -> Double? {
        entry.price ?? prices[entry.type]
    }

    // MARK: Formatting

    static var currencyCode: String { Locale.current.currency?.identifier ?? "USD" }

    static func format(_ amount: Double, cents: Bool = true) -> String {
        amount.formatted(.currency(code: currencyCode).precision(.fractionLength(cents ? 2 : 0)))
    }

    /// Typed text to an amount, accepting "2.50", "2,50" or "$2.50".
    static func parse(_ text: String) -> Double? {
        let cleaned = text.filter { $0.isNumber || $0 == "." || $0 == "," }
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned) ?? (try? Double(cleaned, format: .number))
    }
}

/// Spending over a set of drinks.
struct SpendingSummary {
    let total: Double
    let pricedCount: Int
    let unpricedCount: Int
    /// Most money first.
    let byType: [(type: DrinkType, total: Double, count: Int)]

    var averagePerDrink: Double? { pricedCount > 0 ? total / Double(pricedCount) : nil }

    @MainActor
    init(entries: [DrinkEntry], priceBook: PriceBook = .shared) {
        var total = 0.0, priced = 0, unpriced = 0
        var perType: [DrinkType: (Double, Int)] = [:]
        for entry in entries {
            guard let cost = priceBook.cost(of: entry) else { unpriced += 1; continue }
            total += cost
            priced += 1
            let current = perType[entry.type] ?? (0, 0)
            perType[entry.type] = (current.0 + cost, current.1 + 1)
        }
        self.total = total
        self.pricedCount = priced
        self.unpricedCount = unpriced
        self.byType = perType.map { (type: $0.key, total: $0.value.0, count: $0.value.1) }
            .sorted { $0.total > $1.total }
    }
}
