import Foundation

/// Which unit volumes are shown in. Everything is stored and synced in US
/// fluid ounces; this only changes what people see and type.
enum VolumeUnit: String, CaseIterable, Identifiable, Sendable {
    case automatic
    case ounces
    case metric

    static let storageKey = "volumeUnit"

    var id: String { rawValue }

    /// Read from the app group so widgets follow the app's setting.
    static var current: VolumeUnit {
        let raw = UserDefaults(suiteName: SharedDataManager.appGroupID)?.string(forKey: storageKey)
        return raw.flatMap(VolumeUnit.init(rawValue:)) ?? .automatic
    }

    var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .ounces: return "Ounces (oz)"
        case .metric: return "Metric (mL, L)"
        }
    }

    var usesMetric: Bool {
        switch self {
        case .automatic: return Locale.current.measurementSystem != .us
        case .ounces: return false
        case .metric: return true
        }
    }
}

/// Formats ounce amounts in the person's chosen unit.
enum Volume {
    static let millilitersPerOunce = 29.5735

    static var usesMetric: Bool { VolumeUnit.current.usesMetric }

    private static func number(_ value: Double, maxFraction: Int) -> String {
        value.formatted(.number.precision(.fractionLength(0...maxFraction)))
    }

    // MARK: Single drinks

    /// One drink's size: "12 oz", "7.5 oz" or "355 mL".
    static func drink(_ ounces: Double) -> String {
        usesMetric
            ? "\(number((ounces * millilitersPerOunce).rounded(), maxFraction: 0)) mL"
            : "\(number(ounces, maxFraction: 1)) oz"
    }

    /// For VoiceOver and Siri: "12 ounces" or "355 milliliters".
    static func drinkSpoken(_ ounces: Double) -> String {
        usesMetric
            ? "\(number((ounces * millilitersPerOunce).rounded(), maxFraction: 0)) milliliters"
            : "\(number(ounces, maxFraction: 1)) ounces"
    }

    /// A day-sized amount split for tiles, never switching to liters:
    /// ("36", "oz") or ("1,065", "mL").
    static func dayParts(_ ounces: Double) -> (value: String, unit: String) {
        usesMetric
            ? (number((ounces * millilitersPerOunce).rounded(), maxFraction: 0), "mL")
            : (number(ounces.rounded(), maxFraction: 0), "oz")
    }

    /// A day's amount: "36 oz" or "1,065 mL".
    static func day(_ ounces: Double) -> String {
        let parts = dayParts(ounces)
        return "\(parts.value) \(parts.unit)"
    }

    /// Short unit for day amounts, for labels without the number.
    static var dayUnit: String { usesMetric ? "mL" : "oz" }

    /// Long unit name for day amounts: "Ounces" or "Milliliters".
    static var dayUnitName: String { usesMetric ? "Milliliters" : "Ounces" }

    // MARK: Totals

    /// A running total split for stat tiles: ("1,086", "oz"), ("850", "mL") or ("32.1", "L").
    static func totalParts(_ ounces: Double) -> (value: String, unit: String) {
        guard usesMetric else { return (number(ounces.rounded(), maxFraction: 0), "oz") }
        let ml = ounces * millilitersPerOunce
        if ml < 1000 { return (number(ml.rounded(), maxFraction: 0), "mL") }
        return (number(ml / 1000, maxFraction: 1), "L")
    }

    /// A running total: "1,086 oz", "850 mL" or "32.1 L".
    static func total(_ ounces: Double) -> String {
        let parts = totalParts(ounces)
        return "\(parts.value) \(parts.unit)"
    }

    /// Long name of a total's unit, for labels such as "OUNCES" or "LITERS".
    static func totalUnitName(_ ounces: Double) -> String {
        switch totalParts(ounces).unit {
        case "mL": return "Milliliters"
        case "L": return "Liters"
        default: return "Ounces"
        }
    }

    /// For VoiceOver and Siri: "1,086 ounces" or "32.1 liters".
    static func totalSpoken(_ ounces: Double) -> String {
        let parts = totalParts(ounces)
        return "\(parts.value) \(totalUnitName(ounces).lowercased())"
    }

    // MARK: Big amounts

    /// A year's worth: gallons or liters.
    static func large(_ ounces: Double) -> (value: Double, unit: String) {
        usesMetric
            ? ((ounces * millilitersPerOunce / 1000).rounded(), "liters")
            : (ounces / 128, "gallons")
    }

    // MARK: Typing an amount

    /// The short unit people type in: "oz" or "mL".
    static var inputUnit: String { usesMetric ? "mL" : "oz" }

    /// Ounces as the number shown in an input field.
    static func inputValue(fromOunces ounces: Double) -> Double {
        usesMetric ? (ounces * millilitersPerOunce).rounded() : ounces
    }

    /// Ounces as text for an input field: "6.0" oz or "177" mL.
    static func inputText(fromOunces ounces: Double) -> String {
        usesMetric
            ? String(format: "%.0f", (ounces * millilitersPerOunce).rounded())
            : String(format: "%.1f", ounces)
    }

    /// Typed text back to ounces, accepting "12.5" or a local "12,5".
    static func ounces(fromInputText text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let value = Double(trimmed) ?? (try? Double(trimmed, format: .number)) else { return nil }
        return ounces(fromInput: value)
    }

    /// A typed number back to ounces.
    static func ounces(fromInput value: Double) -> Double {
        usesMetric ? value / millilitersPerOunce : value
    }
}
