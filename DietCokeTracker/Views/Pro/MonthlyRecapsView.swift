import SwiftUI

// MARK: - Stats card

/// Stats → Monthly Recaps: last month's card as a teaser, opening the list.
struct MonthlyRecapsSection: View {
    @EnvironmentObject private var store: DrinkStore

    var body: some View {
        ProSectionCard(title: "Monthly Recaps", icon: "calendar.badge.clock", tint: .orange) {
            ProGate(feature: .recaps) {
                NavigationLink {
                    MonthlyRecapsView()
                } label: {
                    HStack(spacing: 14) {
                        if let latest = MonthlyRecapsView.months(in: store.entries).first,
                           let recap = WrappedCalculator.makeMonth(containing: latest, entries: store.entries) {
                            WrappedShareCard(wrapped: recap)
                                .scaleEffect(0.22, anchor: .topLeading)
                                .frame(width: WrappedShareCard.size.width * 0.22,
                                       height: WrappedShareCard.size.height * 0.22,
                                       alignment: .topLeading)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .allowsHitTesting(false)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Your month, wrapped")
                                .font(.headline)
                            Text("A shareable card for every month you've logged.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - List

struct MonthlyRecapsView: View {
    @EnvironmentObject private var store: DrinkStore
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    /// First day of each month with at least one drink, newest first.
    static func months(in entries: [DrinkEntry], calendar: Calendar = .current) -> [Date] {
        let starts = Set(entries.compactMap { calendar.dateInterval(of: .month, for: $0.timestamp)?.start })
        return starts.sorted(by: >)
    }

    var body: some View {
        let months = Self.months(in: store.entries)
        List {
            if months.isEmpty {
                Text("Log a drink and your first recap shows up here.")
                    .foregroundStyle(.secondary)
            }
            ForEach(months, id: \.self) { month in
                NavigationLink {
                    MonthRecapDetailView(month: month)
                } label: {
                    HStack {
                        Text(month.formatted(.dateTime.month(.wide).year()))
                            .font(.body.weight(.medium))
                        Spacer()
                        Text("\(store.entries.filter { Calendar.current.isDate($0.timestamp, equalTo: month, toGranularity: .month) }.count) drinks")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Monthly Recaps")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Detail

struct MonthRecapDetailView: View {
    let month: Date
    @EnvironmentObject private var store: DrinkStore
    @EnvironmentObject private var badgeStore: BadgeStore
    @EnvironmentObject private var purchaseService: PurchaseService
    @State private var style: RecapCardStyle = .midnight
    @State private var shareImage: UIImage?
    @State private var showingPaywall = false

    private var recap: YearWrapped? {
        let frozen = Set(SharedDataManager.sharedDefaults?.stringArray(forKey: "usedFreezeDates") ?? [])
        return WrappedCalculator.makeMonth(
            containing: month,
            entries: store.entries,
            badges: badgeStore.earnedBadges,
            frozenDates: frozen
        )
    }

    var body: some View {
        ZStack {
            WrappedPalette.midnight.background.ignoresSafeArea()
            if let recap {
                VStack(spacing: 18) {
                    GeometryReader { geo in
                        let scale = min(geo.size.width / WrappedShareCard.size.width,
                                        geo.size.height / WrappedShareCard.size.height)
                        WrappedShareCard(wrapped: recap, style: style)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                            .scaleEffect(scale)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }

                    RecapStylePicker(style: $style, isPremium: purchaseService.isPremium) {
                        showingPaywall = true
                    }
                    .padding(.horizontal, 24)

                    if let shareImage {
                        ShareLink(
                            item: Image(uiImage: shareImage),
                            message: Text("My \(recap.periodTitle ?? "") in \(recap.drinkName), tracked with FridgeCig."),
                            preview: SharePreview("My FridgeCig recap", image: Image(uiImage: shareImage))
                        ) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(Capsule().fill(Color.dietCokeRed))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 24)
                    }
                }
                .padding(.vertical)
                .onAppear { shareImage = WrappedShareCard.render(recap, style: style) }
                .onChange(of: style) { _, newStyle in
                    shareImage = WrappedShareCard.render(recap, style: newStyle)
                }
            }
        }
        .navigationTitle(month.formatted(.dateTime.month(.wide).year()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .sheet(isPresented: $showingPaywall) {
            PaywallView(highlight: .recaps)
        }
    }
}
