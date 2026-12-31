import SwiftUI

// MARK: - Slide list

enum WrappedSlide: String, Identifiable, CaseIterable {
    case intro
    case total
    case volume
    case consistency
    case months
    case format
    case brands
    case timing
    case biggestDay
    case collection
    case ratings
    case badges
    case persona
    case summary

    var id: String { rawValue }

    var palette: WrappedPalette {
        switch self {
        case .intro: return .red
        case .total: return .midnight
        case .volume: return .ice
        case .consistency: return .ember
        case .months: return .silver
        case .format: return .red
        case .brands: return .midnight
        case .timing: return .plum
        case .biggestDay: return .ember
        case .collection: return .gold
        case .ratings: return .ice
        case .badges: return .plum
        case .persona: return .red
        case .summary: return .midnight
        }
    }

    /// Only the slides this person has data for, in story order.
    static func slides(for w: YearWrapped) -> [WrappedSlide] {
        allCases.filter { slide in
            switch slide {
            case .brands: return w.brands.count > 1 || w.strayCount > 0
            case .consistency: return w.showsConsistency
            case .timing: return w.showsTiming
            case .biggestDay: return (w.biggestDay?.count ?? 0) > 1
            case .collection: return !w.specialEditions.isEmpty || !w.statesCollected.isEmpty
            case .ratings: return w.ratedCount >= 5
            case .badges: return !w.badgesEarned.isEmpty
            default: return true
            }
        }
    }
}

// MARK: - Slide content

struct WrappedSlideView: View {
    let slide: WrappedSlide
    let wrapped: YearWrapped

    private var p: WrappedPalette { slide.palette }

    var body: some View {
        Group {
            switch slide {
            case .intro: intro
            case .total: total
            case .volume: volume
            case .consistency: consistency
            case .months: months
            case .format: format
            case .brands: brands
            case .timing: timing
            case .biggestDay: biggestDay
            case .collection: collection
            case .ratings: ratings
            case .badges: badges
            case .persona: persona
            case .summary: EmptyView() // rendered by the story view (needs share actions)
            }
        }
        .foregroundStyle(p.foreground)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
    }

    // MARK: Intro

    private var intro: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            WrappedEyebrow(text: "FridgeCig Wrapped", color: p.secondary).wrappedReveal(0)
            Text(String(wrapped.year))
                .font(.wrappedHero(132))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .wrappedReveal(1)
            Text("Your year in \(wrapped.drinkName).")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .wrappedReveal(2)
            Text(wrapped.isComplete
                 ? "Every crack, every pour, every fountain run. Let's look back."
                 : "Every crack, every pour, every fountain run so far. Let's look back.")
                .font(.title3)
                .foregroundStyle(p.secondary)
                .wrappedReveal(3)
            Spacer()
            Label("Tap to continue", systemImage: "hand.tap.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(p.secondary)
                .frame(maxWidth: .infinity)
                .wrappedReveal(5)
        }
    }

    // MARK: Total

    private var total: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            WrappedEyebrow(text: "The big number", color: p.accent).wrappedReveal(0)
            Text("You logged").font(.title.bold()).wrappedReveal(1)
            CountingNumber(target: Double(wrapped.totalDrinks))
                .font(.wrappedHero(140))
                .minimumScaleFactor(0.4)
                .lineLimit(1)
                .foregroundStyle(p.accent)
                .wrappedReveal(1)
            Text("\(wrapped.totalNoun) \(wrapped.periodLabel).")
                .font(.title.bold())
                .wrappedReveal(2)
            Text("That's \(Volume.total(wrapped.totalOunces)), or about \(wrapped.cansEquivalent) cans' worth.")
                .font(.title3)
                .foregroundStyle(p.secondary)
                .wrappedReveal(3)
            if wrapped.importedDrinks > 0 {
                Label("Includes \(wrapped.importedDrinks) you added from before FridgeCig", systemImage: "square.and.arrow.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(p.secondary)
                    .padding(.top, 4)
                    .wrappedReveal(4)
            }
            Spacer()
        }
    }

    // MARK: Volume

    private var volume: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            WrappedEyebrow(text: "By volume", color: p.accent).wrappedReveal(0)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                CountingNumber(target: Volume.large(wrapped.totalOunces).value, decimals: Volume.usesMetric ? 0 : 1)
                    .font(.wrappedHero(110))
                    .minimumScaleFactor(0.4)
                    .lineLimit(1)
                Text(Volume.large(wrapped.totalOunces).unit).font(.title.bold())
            }
            .wrappedReveal(1)
            Text(volumeComparison)
                .font(.title2.weight(.semibold))
                .wrappedReveal(2)

            if wrapped.caffeineMg > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    Label {
                        Text("\(wrapped.caffeineMg / 1000, format: .number.precision(.fractionLength(1))) g of caffeine")
                    } icon: {
                        Image(systemName: "bolt.fill")
                    }
                    .font(.headline)
                    Text("About \(wrapped.coffeeCupsEquivalent) cups of coffee, minus the coffee.")
                        .font(.subheadline)
                        .foregroundStyle(p.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.35)))
                .padding(.top, 12)
                .wrappedReveal(3)
            }
            Spacer()
        }
    }

    private var volumeComparison: String {
        if wrapped.bathtubs >= 1 {
            let tubs = wrapped.bathtubs.formatted(.number.precision(.fractionLength(wrapped.bathtubs < 10 ? 1 : 0)))
            return "Enough to fill \(tubs) bathtubs. Please don't."
        }
        return "Roughly \(wrapped.twoLiterEquivalent) two-liter bottles, back to back."
    }

    // MARK: Consistency

    private var consistency: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            WrappedEyebrow(text: "Showing up", color: p.accent).wrappedReveal(0)

            HStack(spacing: 22) {
                ConsistencyRing(fraction: wrapped.daysLoggedFraction, color: p.foreground)
                    .frame(width: 130, height: 130)

                VStack(alignment: .leading, spacing: 2) {
                    CountingNumber(target: Double(wrapped.daysLogged))
                        .font(.wrappedHero(64))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    Text(wrapped.importedDrinks > 0
                         ? "days logged in FridgeCig"
                         : "days with at least one \(wrapped.drinkShortPlural.dropLast())")
                        .font(.headline)
                        .foregroundStyle(p.secondary)
                }
            }
            .wrappedReveal(1)

            if let streak = wrapped.longestStreak, streak.length > 1 {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Longest streak", systemImage: "flame.fill")
                        .font(.headline)
                        .foregroundStyle(p.accent)
                    Text("\(streak.length) days in a row")
                        .font(.wrappedHero(40))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text("\(streak.start.formatted(.dateTime.month(.abbreviated).day())) – \(streak.end.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(p.secondary)
                }
                .padding(.top, 8)
                .wrappedReveal(2)
            }
            Spacer()
        }
    }

    // MARK: Months

    private var months: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            WrappedEyebrow(text: "Month by month", color: p.accent).wrappedReveal(0)
            if let name = wrapped.peakMonthName, let idx = wrapped.peakMonthIndex {
                Text("\(name) was\nyour month.")
                    .font(.wrappedHero(46))
                    .minimumScaleFactor(0.6)
                    .wrappedReveal(1)
                Text("\(wrapped.monthlyCounts[idx]) \(wrapped.drinkShortPlural) in a single month.")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(p.secondary)
                    .wrappedReveal(2)
            }
            MonthBars(counts: wrapped.monthlyCounts, highlight: wrapped.peakMonthIndex, palette: p)
                .frame(height: 200)
                .padding(.top, 12)
                .wrappedReveal(3)
            Spacer()
        }
    }

    // MARK: Format

    private var format: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            WrappedEyebrow(text: "Your go-to", color: p.secondary).wrappedReveal(0)
            if let top = wrapped.topType {
                DrinkTypeGlyph(type: top.type)
                    .frame(width: 88, height: 88)
                    .wrappedReveal(1)
                Text(top.type.displayName)
                    .font(.wrappedHero(48))
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                    .wrappedReveal(1)
                Text("\(top.count) times. That's \(Double(top.count) / Double(max(wrapped.totalDrinks, 1)), format: .percent.precision(.fractionLength(0))) of everything you logged.")
                    .font(.title3)
                    .foregroundStyle(p.secondary)
                    .wrappedReveal(2)
            }
            let runnersUp = Array(wrapped.types.dropFirst().prefix(3))
            if !runnersUp.isEmpty {
                VStack(spacing: 10) {
                    ForEach(Array(runnersUp.enumerated()), id: \.element.id) { i, item in
                        HStack {
                            Text("#\(i + 2)").font(.headline.monospacedDigit()).foregroundStyle(p.secondary)
                            Text(item.type.displayName).font(.headline)
                            Spacer()
                            Text("\(item.count)").font(.headline.monospacedDigit())
                        }
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.14)))
                .padding(.top, 10)
                .wrappedReveal(3)
            }
            Spacer()
        }
    }

    // MARK: Brands

    private var brands: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            WrappedEyebrow(text: "Brand loyalty", color: p.accent).wrappedReveal(0)
            if let top = wrapped.topBrand {
                Text("Team \(top.brand.shortName).")
                    .font(.wrappedHero(56))
                    .wrappedReveal(1)
                Text("But you kept an open mind.")
                    .font(.title3)
                    .foregroundStyle(p.secondary)
                    .wrappedReveal(2)
            }
            VStack(spacing: 14) {
                ForEach(wrapped.brands) { item in
                    let share = Double(item.count) / Double(max(wrapped.totalDrinks, 1))
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.brand.rawValue).font(.headline)
                            Spacer()
                            Text(share, format: .percent.precision(.fractionLength(0)))
                                .font(.headline.monospacedDigit())
                        }
                        GeometryReader { geo in
                            Capsule().fill(.white.opacity(0.12))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(item.brand == .cokeZero ? p.foreground : item.brand.color)
                                        .frame(width: max(8, geo.size.width * share))
                                }
                        }
                        .frame(height: 12)
                    }
                }
            }
            .padding(.top, 8)
            .wrappedReveal(3)
            if wrapped.strayCount > 0 {
                Label(RegularCokeShame.strayedLine(wrapped.strayCount), systemImage: "eye.slash")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(p.secondary)
                    .wrappedReveal(4)
            }
            Spacer()
        }
    }

    // MARK: Timing

    private var timing: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            WrappedEyebrow(text: "Your hour", color: p.accent).wrappedReveal(0)
            if let hour = wrapped.peakHourText {
                Text(hour)
                    .font(.wrappedHero(120))
                    .minimumScaleFactor(0.4)
                    .lineLimit(1)
                    .wrappedReveal(1)
                Text("is when the fridge door opened most.")
                    .font(.title2.weight(.semibold))
                    .wrappedReveal(2)
            }
            HourBars(counts: wrapped.hourCounts, highlight: wrapped.peakHour, palette: p)
                .frame(height: 110)
                .padding(.vertical, 12)
                .wrappedReveal(3)
            if let day = wrapped.favoriteWeekdayName {
                Text("And your favorite day to indulge? **\(day)**.")
                    .font(.title3)
                    .foregroundStyle(p.secondary)
                    .wrappedReveal(4)
            }
            Spacer()
        }
    }

    // MARK: Biggest day

    private var biggestDay: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            WrappedEyebrow(text: "Your biggest day", color: p.accent).wrappedReveal(0)
            if let day = wrapped.biggestDay {
                Text(day.date.formatted(.dateTime.month(.wide).day()))
                    .font(.wrappedHero(56))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .wrappedReveal(1)
                Text(day.date.formatted(.dateTime.weekday(.wide)))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(p.secondary)
                    .wrappedReveal(1)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    CountingNumber(target: Double(day.count), duration: 0.9)
                        .font(.wrappedHero(120))
                    Text(wrapped.drinkShortPlural).font(.wrappedHero(36))
                }
                .wrappedReveal(2)
                Text("\(Volume.day(day.ounces)) in one day. We're not judging. We're impressed.")
                    .font(.title3)
                    .foregroundStyle(p.secondary)
                    .wrappedReveal(3)
            }
            Spacer()
        }
    }

    // MARK: Collection

    private var collection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            WrappedEyebrow(text: "The collection", color: p.accent).wrappedReveal(0)
            if !wrapped.specialEditions.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    CountingNumber(target: Double(wrapped.specialEditions.count), duration: 0.9)
                        .font(.wrappedHero(96))
                    Text(wrapped.specialEditions.count == 1 ? "special edition" : "special editions")
                        .font(.title2.bold())
                }
                .wrappedReveal(1)

                WrappedFlowLayout(spacing: 8) {
                    ForEach(wrapped.specialEditions.prefix(6)) { item in
                        Label(item.edition.displayName, systemImage: item.edition.icon)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(.white.opacity(0.4)))
                    }
                }
                .wrappedReveal(2)

                if let favorite = wrapped.specialEditions.first, favorite.count > 1 {
                    Text("\(favorite.edition.displayName) was the one you kept coming back to, \(favorite.count) times.")
                        .font(.headline)
                        .foregroundStyle(p.secondary)
                        .wrappedReveal(3)
                }
            }

            if !wrapped.statesCollected.isEmpty {
                HStack(spacing: 14) {
                    Image(systemName: "flag.fill").font(.title)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(wrapped.statesCollected.count) of \(StateCan.all.count) state cans")
                            .font(.title3.bold())
                        Text("collected for America 250")
                            .font(.subheadline)
                            .foregroundStyle(p.secondary)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.4)))
                .padding(.top, 8)
                .wrappedReveal(4)
            }
            Spacer()
        }
    }

    // MARK: Ratings

    private var ratings: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            WrappedEyebrow(text: "The critic", color: p.accent).wrappedReveal(0)
            Text("You rated \(wrapped.ratedCount) drinks.")
                .font(.title.bold())
                .wrappedReveal(1)
            if let rating = wrapped.mostCommonRating {
                Image(systemName: rating.icon)
                    .font(.system(size: 64, weight: .bold))
                    .wrappedReveal(2)
                Text("Mostly \u{201C}\(rating.displayName).\u{201D}")
                    .font(.wrappedHero(48))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .wrappedReveal(2)
                Text(rating.description)
                    .font(.title3)
                    .foregroundStyle(p.secondary)
                    .wrappedReveal(3)
            }
            if wrapped.transcendentCount > 0 {
                Label("\(wrapped.transcendentCount) transcendent moment\(wrapped.transcendentCount == 1 ? "" : "s")", systemImage: "star.fill")
                    .font(.headline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.white.opacity(0.4)))
                    .padding(.top, 6)
                    .wrappedReveal(4)
            }
            Spacer()
        }
    }

    // MARK: Badges

    private var badges: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            WrappedEyebrow(text: "Hardware", color: p.accent).wrappedReveal(0)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                CountingNumber(target: Double(wrapped.badgesEarned.count), duration: 0.9)
                    .font(.wrappedHero(110))
                Text(wrapped.badgesEarned.count == 1 ? "badge" : "badges").font(.title.bold())
            }
            .wrappedReveal(1)
            Text("earned \(wrapped.periodLabel).")
                .font(.title3)
                .foregroundStyle(p.secondary)
                .wrappedReveal(1)

            if let rarest = wrapped.badgesEarned.first {
                HStack(spacing: 14) {
                    Image(systemName: rarest.icon)
                        .font(.system(size: 30, weight: .bold))
                        .frame(width: 60, height: 60)
                        .background(Circle().fill(rarest.rarity.color.opacity(0.9)))
                        .foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Rarest: \(rarest.rarity.displayName)")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(p.accent)
                        Text(rarest.title).font(.title3.bold())
                        Text(rarest.description(for: wrapped.topBrand?.brand ?? .dietCoke))
                            .font(.subheadline)
                            .foregroundStyle(p.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.12)))
                .padding(.top, 8)
                .wrappedReveal(2)
            }
            Spacer()
        }
    }

    // MARK: Persona

    private var persona: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            WrappedEyebrow(text: "Your \(String(wrapped.year)) sipper type", color: p.secondary).wrappedReveal(0)
            Image(systemName: wrapped.persona.icon)
                .font(.system(size: 64, weight: .bold))
                .wrappedReveal(1)
            Text(wrapped.persona.title)
                .font(.wrappedHero(52))
                .minimumScaleFactor(0.5)
                .lineLimit(2)
                .wrappedReveal(2)
            Text(wrapped.persona.tagline)
                .font(.title3)
                .foregroundStyle(p.secondary)
                .wrappedReveal(3)
            Spacer()
        }
    }
}

// MARK: - Layout

/// Left-aligned wrapping row layout for pills.
private struct WrappedFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var indices: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            if !row.indices.isEmpty, row.width + spacing + size.width > width {
                rows.append(row)
                row = Row(y: row.y + row.height + spacing)
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(i)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

// MARK: - Charts

/// Asset icons need `resizable()`, which `DrinkType.iconImage` can't offer.
private struct DrinkTypeGlyph: View {
    let type: DrinkType

    var body: some View {
        if type.usesCustomIcon {
            Image(type.icon).renderingMode(.template).resizable().scaledToFit()
        } else {
            Image(systemName: type.icon).resizable().scaledToFit()
        }
    }
}

private struct ConsistencyRing: View {
    let fraction: Double
    let color: Color
    @State private var shown: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.25), lineWidth: 14)
            RingFill(fraction: shown)
                .stroke(color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
            VStack(spacing: 0) {
                Text(fraction, format: .percent.precision(.fractionLength(0)))
                    .font(.wrappedHero(30))
                Text("of days").font(.caption.bold())
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.2).delay(0.3)) { shown = fraction }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct RingFill: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addArc(
                center: CGPoint(x: rect.midX, y: rect.midY),
                radius: min(rect.width, rect.height) / 2,
                startAngle: .degrees(-90),
                endAngle: .degrees(-90 + 360 * min(max(fraction, 0), 1)),
                clockwise: false
            )
        }
    }
}

private struct MonthBars: View {
    let counts: [Int]
    let highlight: Int?
    let palette: WrappedPalette
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let maxCount = max(counts.max() ?? 1, 1)
        let symbols = Calendar.current.veryShortMonthSymbols
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(counts.indices, id: \.self) { i in
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        VStack {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(i == highlight ? palette.accent : palette.foreground.opacity(0.28))
                                .frame(height: grown ? max(4, geo.size.height * CGFloat(counts[i]) / CGFloat(maxCount)) : 4)
                        }
                    }
                    Text(symbols[i])
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.secondary)
                }
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.8).delay(0.4)) { grown = true }
        }
        .accessibilityElement()
        .accessibilityLabel("Drinks per month")
        .accessibilityValue(counts.enumerated().map { "\(Calendar.current.shortMonthSymbols[$0.offset]) \($0.element)" }.joined(separator: ", "))
    }
}

private struct HourBars: View {
    let counts: [Int]
    let highlight: Int?
    let palette: WrappedPalette

    var body: some View {
        let maxCount = max(counts.max() ?? 1, 1)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(counts.indices, id: \.self) { i in
                    GeometryReader { geo in
                        VStack {
                            Spacer(minLength: 0)
                            Capsule()
                                .fill(i == highlight ? palette.accent : palette.foreground.opacity(0.3))
                                .frame(height: max(3, geo.size.height * CGFloat(counts[i]) / CGFloat(maxCount)))
                        }
                    }
                }
            }
            HStack {
                Text("12a"); Spacer(); Text("6a"); Spacer(); Text("12p"); Spacer(); Text("6p"); Spacer(); Text("11p")
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(palette.secondary)
        }
        .accessibilityElement()
        .accessibilityLabel("Drinks by hour of day")
    }
}
