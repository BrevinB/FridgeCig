import SwiftUI

// MARK: - Palette

/// Each slide gets its own backdrop so tapping through feels like a deck, not a list.
struct WrappedPalette {
    let colors: [Color]
    let foreground: Color
    let secondary: Color
    let accent: Color

    var background: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let red = WrappedPalette(
        colors: [Color(red: 0.93, green: 0.11, blue: 0.19), Color(red: 0.55, green: 0.03, blue: 0.09)],
        foreground: .white, secondary: .white.opacity(0.75), accent: .white
    )
    static let midnight = WrappedPalette(
        colors: [Color(red: 0.09, green: 0.09, blue: 0.11), Color(red: 0.02, green: 0.02, blue: 0.03)],
        foreground: .white, secondary: Color(white: 0.65), accent: Color(red: 0.98, green: 0.22, blue: 0.27)
    )
    static let silver = WrappedPalette(
        colors: [Color(red: 0.94, green: 0.94, blue: 0.96), Color(red: 0.74, green: 0.74, blue: 0.78)],
        foreground: Color(red: 0.10, green: 0.10, blue: 0.12), secondary: Color(red: 0.32, green: 0.32, blue: 0.36),
        accent: Color(red: 0.86, green: 0.07, blue: 0.15)
    )
    static let ice = WrappedPalette(
        colors: [Color(red: 0.78, green: 0.92, blue: 0.99), Color(red: 0.36, green: 0.62, blue: 0.86)],
        foreground: Color(red: 0.04, green: 0.12, blue: 0.24), secondary: Color(red: 0.10, green: 0.24, blue: 0.40),
        accent: Color(red: 0.86, green: 0.07, blue: 0.15)
    )
    static let ember = WrappedPalette(
        colors: [Color(red: 1.0, green: 0.55, blue: 0.16), Color(red: 0.84, green: 0.13, blue: 0.20)],
        foreground: .white, secondary: .white.opacity(0.8), accent: Color(red: 1.0, green: 0.93, blue: 0.62)
    )
    static let plum = WrappedPalette(
        colors: [Color(red: 0.35, green: 0.13, blue: 0.48), Color(red: 0.11, green: 0.04, blue: 0.20)],
        foreground: .white, secondary: Color(red: 0.85, green: 0.76, blue: 0.96), accent: Color(red: 1.0, green: 0.45, blue: 0.70)
    )
    static let gold = WrappedPalette(
        colors: [Color(red: 0.99, green: 0.84, blue: 0.40), Color(red: 0.80, green: 0.55, blue: 0.10)],
        foreground: Color(red: 0.20, green: 0.11, blue: 0.0), secondary: Color(red: 0.36, green: 0.22, blue: 0.04),
        accent: Color(red: 0.62, green: 0.05, blue: 0.10)
    )
}

// MARK: - Count-up number

/// Text that animates its number when `value` changes inside `withAnimation`.
struct CountUpText: View, Animatable {
    var value: Double
    var decimals: Int = 0

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(value, format: .number.precision(.fractionLength(decimals)))
            .monospacedDigit()
    }
}

/// Counts from zero to `target` once on appear (instantly with Reduce Motion).
struct CountingNumber: View {
    let target: Double
    var decimals: Int = 0
    var duration: Double = 1.4
    @State private var shown: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CountUpText(value: shown, decimals: decimals)
            .onAppear {
                if reduceMotion {
                    shown = target
                } else {
                    withAnimation(.easeOut(duration: duration).delay(0.25)) { shown = target }
                }
            }
            .accessibilityLabel(Text(target, format: .number.precision(.fractionLength(decimals))))
    }
}

// MARK: - Reveal

/// Fades and lifts content in, staggered by `order`, every time the slide appears.
struct WrappedReveal: ViewModifier {
    let order: Int
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : 24)
            .onAppear {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.85).delay(0.12 * Double(order))) {
                    visible = true
                }
            }
    }
}

extension View {
    func wrappedReveal(_ order: Int) -> some View {
        modifier(WrappedReveal(order: order))
    }
}

// MARK: - Typography

extension Font {
    static func wrappedHero(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .rounded)
    }

    static let wrappedEyebrow = Font.system(size: 13, weight: .heavy, design: .rounded)
}

struct WrappedEyebrow: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text.uppercased())
            .font(.wrappedEyebrow)
            .tracking(2.4)
            .foregroundStyle(color)
    }
}

// MARK: - Entry card

/// The "your Wrapped is ready" card shown on Home and Stats during the Wrapped window.
struct WrappedEntryCard: View {
    let year: Int
    let isNew: Bool
    var justUnlocked = false
    let action: () -> Void
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.white.opacity(0.18))
                        .frame(width: 52, height: 52)
                    Text(String(year).suffix(2))
                        .font(.wrappedHero(24))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Your \(String(year)) Wrapped")
                            .font(.headline)
                            .foregroundStyle(.white)
                        if isNew {
                            Text("NEW")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(.white))
                                .foregroundStyle(Color.dietCokeRed)
                        }
                    }
                    Text(justUnlocked ? "Unlocked! Tap to watch your year" : "Your year in sips, streaks and cans")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                }

                Spacer(minLength: 0)

                Image(systemName: "play.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.white)
            }
            .padding(16)
            .background(
                ZStack {
                    WrappedPalette.red.background
                    // A few highlights hint at fizz without the cost of the animated bubbles.
                    Circle().fill(.white.opacity(0.10)).frame(width: 120).offset(x: 130, y: -40)
                    Circle().fill(.white.opacity(0.07)).frame(width: 70).offset(x: 70, y: 38)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            )
            .shadow(color: Color.dietCokeRed.opacity(justUnlocked ? 0.55 : 0.3), radius: justUnlocked ? 16 : 10, y: 5)
            .scaleEffect(pulse ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .task(id: justUnlocked) {
            // The parent sets justUnlocked in its own onAppear, which can run after ours.
            guard justUnlocked, !reduceMotion else { return }
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5).repeatCount(3, autoreverses: true)) { pulse = true }
            try? await Task.sleep(for: .milliseconds(1200))
            withAnimation(.easeOut(duration: 0.2)) { pulse = false }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Your \(String(year)) Wrapped\(justUnlocked ? ", just unlocked" : isNew ? ", new" : "")")
        .accessibilityHint("Plays your year in review")
    }
}

// MARK: - Locked card

/// Shown in December to people who haven't logged enough yet, so new installs
/// see Wrapped and have a reason to keep logging.
struct WrappedLockedCard: View {
    let year: Int
    let count: Int

    private var remaining: Int { max(WrappedAvailability.minimumDrinks - count, 0) }
    private var fraction: Double { min(Double(count) / Double(WrappedAvailability.minimumDrinks), 1) }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white.opacity(0.18))
                    .frame(width: 52, height: 52)
                Image(systemName: "lock.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Unlock your \(String(year)) Wrapped")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(remaining == 1 ? "Log 1 more DC to unlock it" : "Log \(remaining) more DCs to unlock it")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                HStack(spacing: 8) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.22))
                            Capsule().fill(.white)
                                .frame(width: max(geo.size.width * fraction, fraction > 0 ? 6 : 0))
                        }
                    }
                    .frame(height: 6)
                    Text("\(min(count, WrappedAvailability.minimumDrinks))/\(WrappedAvailability.minimumDrinks)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(16)
        .background(
            ZStack {
                WrappedPalette.red.background
                Circle().fill(.white.opacity(0.10)).frame(width: 120).offset(x: 130, y: -40)
                Circle().fill(.white.opacity(0.07)).frame(width: 70).offset(x: 70, y: 38)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        )
        .shadow(color: Color.dietCokeRed.opacity(0.3), radius: 10, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(String(year)) Wrapped locked. \(count) of \(WrappedAvailability.minimumDrinks) Diet Cokes logged. Log \(remaining) more to unlock it.")
    }
}

// MARK: - Launcher

/// Shows the entry card when a Wrapped is available and presents the story.
/// In December, people below the minimum see a locked progress card instead.
/// Drop into any screen inside the app's environment.
struct WrappedEntryPoint: View {
    @EnvironmentObject private var store: DrinkStore
    @EnvironmentObject private var importedStore: ImportedTotalsStore
    @EnvironmentObject private var reviewService: ReviewPromptService
    let source: String
    @State private var presented: WrappedYearItem?
    @State private var importing: WrappedYearItem?
    @State private var isNew = false
    @State private var justUnlocked = false
    #if DEBUG
    @AppStorage(WrappedDebugProfile.storageKey) private var debugProfile: WrappedDebugProfile = .off
    #endif

    private enum CardState: Equatable {
        case hidden
        case locked(year: Int, count: Int)
        case ready(year: Int)
    }

    private var state: CardState {
        #if DEBUG
        // Debug profile: always show, even outside Dec/Jan.
        if debugProfile != .off {
            return .ready(year: WrappedAvailability.year() ?? Calendar.current.component(.year, from: Date()))
        }
        #endif
        guard let year = WrappedAvailability.year() else { return .hidden }
        let count = WrappedAvailability.drinkCount(in: year, entries: store.entries, imported: importedStore.yearTotal(year))
        if count >= WrappedAvailability.minimumDrinks { return .ready(year: year) }
        // In January new drinks count toward next year, so there's nothing to unlock.
        return WrappedAvailability.canStillUnlock(year) ? .locked(year: year, count: count) : .hidden
    }

    var body: some View {
        switch state {
        case .hidden:
            EmptyView()
        case .locked(let year, _), .ready(let year):
            VStack(spacing: 10) {
                card
                if WrappedAvailability.canImport(year: year, entries: store.entries, importedTotal: importedStore.yearTotal(year)) {
                    importLink(year: year)
                }
            }
            .sheet(item: $importing) { item in
                WrappedImportView(year: item.year)
            }
        }
    }

    /// For people who tracked earlier in the year somewhere else.
    private func importLink(year: Int) -> some View {
        let added = importedStore.yearTotal(year)
        let isLocked: Bool = { if case .locked = state { return true } else { return false } }()
        return Button {
            importing = WrappedYearItem(year: year)
            TelemetryService.wrappedImportOpened(year: year, source: source)
        } label: {
            Label(
                added > 0
                    ? "\(added) added from before FridgeCig · Edit"
                    : (isLocked ? "Tracked before FridgeCig? Add those drinks to unlock" : "Tracked before FridgeCig? Add those drinks"),
                systemImage: added > 0 ? "square.and.pencil" : "plus.circle"
            )
            .font(.footnote.weight(.semibold))
            .foregroundColor(.dietCokeRed)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var card: some View {
        switch state {
        case .hidden:
            EmptyView()
        case .locked(let year, let count):
            WrappedLockedCard(year: year, count: count)
                .onAppear { WrappedAvailability.setWasLocked(year, true) }
                .transition(.scale(scale: 0.95).combined(with: .opacity))
        case .ready(let year):
            WrappedEntryCard(year: year, isNew: isNew, justUnlocked: justUnlocked) {
                presented = WrappedYearItem(year: year)
                TelemetryService.wrappedOpened(year: year, source: source)
            }
            .onAppear {
                isNew = !WrappedAvailability.hasSeen(year)
                // Crossed the minimum since the locked card was last shown: celebrate once.
                if WrappedAvailability.wasLocked(year) {
                    WrappedAvailability.setWasLocked(year, false)
                    justUnlocked = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
            .transition(.scale(scale: 0.95).combined(with: .opacity))
            .fullScreenCover(item: $presented, onDismiss: {
                isNew = !WrappedAvailability.hasSeen(year)
                justUnlocked = false
                if WrappedAvailability.hasFinished(year) {
                    reviewService.checkForReviewAfterPositiveMoment()
                }
            }) { item in
                WrappedContainerView(year: item.year)
            }
        }
    }
}

struct WrappedYearItem: Identifiable {
    let year: Int
    var id: Int { year }
}

/// Builds the Wrapped from the live stores and plays it.
struct WrappedContainerView: View {
    let year: Int
    @EnvironmentObject private var store: DrinkStore
    @EnvironmentObject private var badgeStore: BadgeStore
    @EnvironmentObject private var stateCanStore: StateCanStore
    @EnvironmentObject private var importedStore: ImportedTotalsStore
    @State private var wrapped: YearWrapped?

    var body: some View {
        ZStack {
            if let wrapped, wrapped.totalDrinks > 0 {
                WrappedStoryView(wrapped: wrapped)
            } else if wrapped != nil {
                WrappedEmptyView(year: year)
            } else {
                WrappedPalette.red.background.ignoresSafeArea()
                ProgressView().tint(.white)
            }
        }
        .task {
            #if DEBUG
            if let sample = WrappedDebugProfile.current.wrapped(year: year) {
                wrapped = sample
                WrappedAvailability.markSeen(year)
                return
            }
            #endif
            let frozen = Set(SharedDataManager.sharedDefaults?.stringArray(forKey: "usedFreezeDates") ?? [])
            wrapped = WrappedCalculator.make(
                year: year,
                entries: store.entries,
                badges: badgeStore.earnedBadges,
                stateCanDates: stateCanStore.records.compactMapValues(\.collectedAt),
                frozenDates: frozen,
                imported: importedStore.totals(for: year)
            )
            wrapped?.strayCount = store.allEntries.filter {
                $0.brand.isRegularCoke && Calendar.current.component(.year, from: $0.timestamp) == year
            }.count
            WrappedAvailability.markSeen(year)
        }
    }
}

/// Reached only via a deep link to a year with nothing logged.
private struct WrappedEmptyView: View {
    let year: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            WrappedPalette.red.background.ignoresSafeArea()
            VStack(spacing: 16) {
                Text(String(year)).font(.wrappedHero(72))
                Text("Nothing logged in \(String(year)) yet.")
                    .font(.title3.weight(.semibold))
                Button("Close") { dismiss() }
                    .font(.headline)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(.white.opacity(0.2)))
            }
            .foregroundStyle(.white)
        }
    }
}
