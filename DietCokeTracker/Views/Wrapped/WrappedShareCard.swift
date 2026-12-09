import SwiftUI

/// The 9:16 summary card. Laid out at 360×640 pt and rendered at 3× for a
/// 1080×1920 story image. Keep it static: no `onAppear` animations, or the
/// rendered image captures the "before" state.
struct WrappedShareCard: View {
    let wrapped: YearWrapped
    var style: RecapCardStyle = .midnight

    static let size = CGSize(width: 360, height: 640)

    private var fg: Color { style.palette.foreground }
    private var dim: Color { style.palette.foreground.opacity(0.68) }
    private var red: Color { style.accent }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(wrapped.isMonthRecap ? "FRIDGECIG RECAP" : "FRIDGECIG WRAPPED")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(dim)
                Spacer()
                Text(wrapped.periodTitle?.uppercased() ?? String(wrapped.year))
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(red)
            }

            Spacer(minLength: 18)

            Text(wrapped.totalDrinks, format: .number)
                .font(.wrappedHero(96))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(fg)
            Text("\(wrapped.totalNoun) \(wrapped.periodLabel)")
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(fg)
            Text("\(Volume.large(wrapped.totalOunces).value, format: .number.precision(.fractionLength(Volume.usesMetric ? 0 : 1))) \(Volume.large(wrapped.totalOunces).unit)\(wrapped.showsConsistency ? " · \(wrapped.daysLogged) days logged" : "")")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(dim)
                .padding(.top, 4)

            Spacer(minLength: 18)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                let stats = Array(statTiles.prefix(4))
                ForEach(Array(stride(from: 0, to: stats.count, by: 2)), id: \.self) { i in
                    GridRow {
                        tile(stats[i].label, stats[i].value)
                        if i + 1 < stats.count {
                            tile(stats[i + 1].label, stats[i + 1].value)
                        } else {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
                if !wrapped.specialEditions.isEmpty || !wrapped.badgesEarned.isEmpty {
                    GridRow {
                        tile("Special editions", "\(wrapped.specialEditions.count)")
                        tile("Badges earned", "\(wrapped.badgesEarned.count)")
                    }
                }
            }

            Spacer(minLength: 18)

            HStack(spacing: 12) {
                Image(systemName: wrapped.persona.icon)
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(red))
                    .foregroundStyle(style == .midnight || style == .red ? .white : style.palette.colors.first ?? .white)
                VStack(alignment: .leading, spacing: 1) {
                    Text("SIPPER TYPE")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(dim)
                    Text(wrapped.persona.title)
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(fg)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(fg.opacity(0.08)))

            Spacer(minLength: 16)

            HStack {
                Text("Tracked with FridgeCig")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(dim)
                Spacer()
                Image(systemName: "bubbles.and.sparkles.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(dim)
            }
        }
        .padding(26)
        .frame(width: Self.size.width, height: Self.size.height)
        // Background, not a ZStack sibling: the oversized glow must not widen the layout.
        .background {
            ZStack {
                style.palette.background
                backdrop
            }
        }
        .clipped()
    }

    private struct StatTile {
        let label: String
        let value: String
    }

    /// Best stats first. Streak and hour drop out when they'd be empty or not meaningful
    /// (e.g. most of the year was imported as monthly totals), and the next one fills in.
    private var statTiles: [StatTile] {
        var tiles: [StatTile] = []
        if let top = wrapped.topType {
            tiles.append(StatTile(label: "Go-to", value: top.type.displayName))
        }
        if let streak = wrapped.longestStreak, streak.length > 1 {
            tiles.append(StatTile(label: "Longest streak", value: "\(streak.length) days"))
        }
        if !wrapped.isMonthRecap, let month = wrapped.peakMonthName {
            tiles.append(StatTile(label: "Peak month", value: month))
        }
        if wrapped.showsTiming, let hour = wrapped.peakHourText {
            tiles.append(StatTile(label: "Your hour", value: hour))
        }
        // Fallbacks
        if wrapped.coffeeCupsEquivalent > 0 {
            tiles.append(StatTile(label: "Caffeine", value: "≈ \(wrapped.coffeeCupsEquivalent.formatted()) coffees"))
        }
        if let day = wrapped.biggestDay, day.count > 1 {
            tiles.append(StatTile(label: "Biggest day", value: "\(day.count) on \(day.date.formatted(.dateTime.month(.abbreviated).day()))"))
        }
        if wrapped.brands.count > 1, let brand = wrapped.topBrand {
            tiles.append(StatTile(label: "Top pick", value: brand.brand.rawValue))
        }
        tiles.append(StatTile(label: "Cans' worth", value: "\(wrapped.cansEquivalent.formatted()) cans"))
        return tiles
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(dim)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(fg)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fg.opacity(0.08)))
    }

    /// Big red arc and a few static bubbles, so the card reads as FridgeCig at a glance.
    private var backdrop: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [red.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 240))
                .frame(width: 480, height: 480)
                .offset(x: 150, y: -230)
            ForEach(Array(Self.bubbles.enumerated()), id: \.offset) { _, b in
                Circle()
                    .stroke(fg.opacity(0.14), lineWidth: 1.2)
                    .frame(width: b.2, height: b.2)
                    .offset(x: b.0, y: b.1)
            }
        }
    }

    private static let bubbles: [(CGFloat, CGFloat, CGFloat)] = [
        (130, -250, 26), (95, -200, 12), (150, -165, 18), (60, -270, 8), (120, -120, 9)
    ]

    /// Renders the card to a 1080×1920 image.
    @MainActor
    static func render(_ wrapped: YearWrapped, style: RecapCardStyle = .midnight) -> UIImage? {
        let renderer = ImageRenderer(content: WrappedShareCard(wrapped: wrapped, style: style))
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(size)
        return renderer.uiImage
    }
}
