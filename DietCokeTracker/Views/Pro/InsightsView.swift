import SwiftUI
import Charts

// MARK: - Numbers

/// Patterns across every logged drink. Pure, so it's cheap to test.
struct DrinkInsights {
    let dayCounts: [Date: Int]          // start of day → drinks
    let hourly: [Int]                   // 24 buckets
    let weekday: [Int]                  // 7 buckets, Calendar weekday order (Sun = 0)
    let months: [(month: Date, count: Int)]  // last 12 months, oldest first
    let caffeineThisMonthMg: Double
    let daysLoggedThisMonth: Int

    init(entries: [DrinkEntry], now: Date = Date(), calendar: Calendar = .current) {
        var dayCounts: [Date: Int] = [:]
        var hourly = Array(repeating: 0, count: 24)
        var weekday = Array(repeating: 0, count: 7)
        for entry in entries {
            dayCounts[calendar.startOfDay(for: entry.timestamp), default: 0] += 1
            hourly[calendar.component(.hour, from: entry.timestamp)] += 1
            weekday[calendar.component(.weekday, from: entry.timestamp) - 1] += 1
        }
        self.dayCounts = dayCounts
        self.hourly = hourly
        self.weekday = weekday

        let thisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
        self.months = (0..<12).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .month, value: -back, to: thisMonth) else { return nil }
            let count = entries.filter { calendar.isDate($0.timestamp, equalTo: start, toGranularity: .month) }.count
            return (start, count)
        }

        let monthEntries = entries.filter { calendar.isDate($0.timestamp, equalTo: now, toGranularity: .month) }
        self.caffeineThisMonthMg = monthEntries.reduce(0) { $0 + $1.ounces * WrappedCalculator.caffeinePerOunce($1.brand) }
        self.daysLoggedThisMonth = Set(monthEntries.map { calendar.startOfDay(for: $0.timestamp) }).count
    }

    var peakHour: Int? {
        guard let max = hourly.max(), max > 0 else { return nil }
        return hourly.firstIndex(of: max)
    }

    var peakWeekday: Int? {
        guard let max = weekday.max(), max > 0 else { return nil }
        return weekday.firstIndex(of: max)
    }

    var caffeinePerLoggedDayMg: Double? {
        daysLoggedThisMonth > 0 ? caffeineThisMonthMg / Double(daysLoggedThisMonth) : nil
    }
}

// MARK: - Stats card

/// Stats → Deeper Stats teaser that opens the full screen.
struct InsightsSection: View {
    @EnvironmentObject private var store: DrinkStore

    var body: some View {
        let insights = DrinkInsights(entries: store.entries)
        ProSectionCard(title: "Deeper Stats", icon: "chart.xyaxis.line", tint: .indigo) {
            ProGate(feature: .insights) {
                NavigationLink {
                    InsightsView()
                } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        YearHeatMap(dayCounts: insights.dayCounts, weeks: 53)
                            .frame(height: 96)
                        HStack {
                            if let hour = insights.peakHour {
                                insightChip("Peak hour", InsightsView.hourLabel(hour))
                            }
                            if let day = insights.peakWeekday {
                                insightChip("Top day", Calendar.current.weekdaySymbols[day])
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func insightChip(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold))
        }
        .padding(.trailing, 12)
    }
}

// MARK: - Full screen

struct InsightsView: View {
    @EnvironmentObject private var store: DrinkStore
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    static func hourLabel(_ hour: Int) -> String {
        var components = DateComponents()
        components.hour = hour
        let date = Calendar.current.date(from: components) ?? Date()
        return date.formatted(.dateTime.hour())
    }

    var body: some View {
        let insights = DrinkInsights(entries: store.entries)
        ScrollView {
            VStack(spacing: 16) {
                ProSectionCard(title: "Your Year", icon: "calendar", tint: .dietCokeRed) {
                    YearHeatMap(dayCounts: insights.dayCounts, weeks: 53)
                        .frame(height: 112)
                    Text("Each square is a day. Darker means more DCs.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ProSectionCard(title: "Time of Day", icon: "clock.fill", tint: .orange) {
                    Chart(Array(insights.hourly.enumerated()), id: \.offset) { hour, count in
                        BarMark(x: .value("Hour", hour), y: .value("Drinks", count))
                            .foregroundStyle(hour == insights.peakHour ? Color.dietCokeRed : Color.dietCokeRed.opacity(0.35))
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                            AxisValueLabel { Text(Self.hourLabel(value.as(Int.self) ?? 0)) }
                        }
                    }
                    .frame(height: 140)
                    if let hour = insights.peakHour {
                        Text("You reach for one most around \(Self.hourLabel(hour)).")
                            .font(.subheadline)
                    }
                }

                ProSectionCard(title: "Day of Week", icon: "calendar.day.timeline.left", tint: .blue) {
                    Chart(Array(insights.weekday.enumerated()), id: \.offset) { day, count in
                        BarMark(x: .value("Day", Calendar.current.shortWeekdaySymbols[day]), y: .value("Drinks", count))
                            .foregroundStyle(day == insights.peakWeekday ? Color.blue : Color.blue.opacity(0.35))
                    }
                    .frame(height: 140)
                    if let day = insights.peakWeekday {
                        Text("\(Calendar.current.weekdaySymbols[day])s are your biggest DC day.")
                            .font(.subheadline)
                    }
                }

                ProSectionCard(title: "Last 12 Months", icon: "chart.line.uptrend.xyaxis", tint: .indigo) {
                    Chart(insights.months, id: \.month) { item in
                        BarMark(x: .value("Month", item.month, unit: .month), y: .value("Drinks", item.count))
                            .foregroundStyle(Color.indigo.gradient)
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .month, count: 2)) {
                            AxisValueLabel(format: .dateTime.month(.abbreviated))
                        }
                    }
                    .frame(height: 150)
                }

                ProSectionCard(title: "Caffeine This Month", icon: "bolt.fill", tint: .yellow) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(insights.caffeineThisMonthMg, format: .number.precision(.fractionLength(0)))
                            .font(.system(size: 34, weight: .black, design: .rounded))
                        Text("mg").font(.headline).foregroundStyle(.secondary)
                    }
                    if let perDay = insights.caffeinePerLoggedDayMg {
                        Text("About \(perDay, format: .number.precision(.fractionLength(0))) mg on days you logged. Based on 46 mg per 12 oz Diet Coke and 34 mg per 12 oz Coke Zero.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
        }
        .background(themeManager.backgroundColor(for: colorScheme).ignoresSafeArea())
        .navigationTitle("Deeper Stats")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Heat map

/// GitHub-style grid of days, newest week on the right.
struct YearHeatMap: View {
    let dayCounts: [Date: Int]
    let weeks: Int

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let todayColumnStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let maxCount = max(dayCounts.values.max() ?? 1, 1)

        GeometryReader { geo in
            let gap: CGFloat = 2
            // Square size comes from the height; show as many weeks (up to `weeks`) as fit across.
            let side = max((geo.size.height - gap * 6) / 7, 2)
            let columns = max(1, min(weeks, Int((geo.size.width + gap) / (side + gap))))
            let firstWeek = calendar.date(byAdding: .weekOfYear, value: -(columns - 1), to: todayColumnStart) ?? today
            HStack(alignment: .top, spacing: gap) {
                ForEach(0..<columns, id: \.self) { week in
                    VStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { day in
                            let date = calendar.date(byAdding: .day, value: week * 7 + day, to: firstWeek) ?? today
                            let count = dayCounts[date] ?? 0
                            RoundedRectangle(cornerRadius: side * 0.25)
                                .fill(color(count: count, max: maxCount))
                                .frame(width: side, height: side)
                                .opacity(date > today ? 0 : 1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        }
        .accessibilityElement()
        .accessibilityLabel("Heat map of days with drinks logged over recent weeks")
    }

    private func color(count: Int, max: Int) -> Color {
        guard count > 0 else { return Color.secondary.opacity(0.15) }
        let strength = 0.3 + 0.7 * Double(count) / Double(max)
        return Color.dietCokeRed.opacity(strength)
    }
}
