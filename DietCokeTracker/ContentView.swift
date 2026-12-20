import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: DrinkStore
    @EnvironmentObject var badgeStore: BadgeStore
    @EnvironmentObject var milestoneService: MilestoneCardService
    @EnvironmentObject var preferences: UserPreferences
    @EnvironmentObject var notificationService: NotificationService
    @EnvironmentObject var reviewService: ReviewPromptService
    @EnvironmentObject var networkMonitor: NetworkMonitor
    @EnvironmentObject var offlineQueue: OfflineQueue
    @EnvironmentObject var deepLinkHandler: DeepLinkHandler
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var activityService: ActivityFeedService

    @State private var showingAddDrink = false
    /// Seeds the add-drink form with the usual picked during onboarding.
    @State private var addDrinkInitialType: DrinkType?
    // Celebration is queued while the AddDrink sheet is still up, then
    // presented from its onDismiss so the two sheets never collide.
    @State private var pendingCelebration: LoggedDrinkCelebration?
    @State private var presentedCelebration: LoggedDrinkCelebration?
    @State private var selectedTab: RootTab = .today
    @State private var showingBadgeToast = false
    @State private var showingShareSheet = false
    @State private var showingMilestoneCard = false
    @State private var showingWhatsNew = false
    @State private var showingPaywallFromDeepLink = false
    @State private var showingTodayRecap = false

    enum RootTab { case today, social, badges, stats, more }
    @State private var morePath: [MoreDestination] = []

    var body: some View {
        mainContent
            .animation(.spring(response: 0.4), value: showingBadgeToast)
            .modifier(ContentViewChangeHandlers(
                badgeStore: badgeStore,
                store: store,
                reviewService: reviewService,
                milestoneService: milestoneService,
                showingBadgeToast: $showingBadgeToast,
                showingMilestoneCard: $showingMilestoneCard
            ))
            .modifier(ContentViewSheets(
                milestoneService: milestoneService,
                badgeStore: badgeStore,
                preferences: preferences,
                reviewService: reviewService,
                showingMilestoneCard: $showingMilestoneCard,
                showingShareSheet: $showingShareSheet,
                showingWhatsNew: $showingWhatsNew,
                showingPaywallFromDeepLink: $showingPaywallFromDeepLink,
                showingTodayRecap: $showingTodayRecap
            ))
            .modifier(ContentViewDeepLinks(
                deepLinkHandler: deepLinkHandler,
                selectedTab: $selectedTab,
                morePath: $morePath,
                showingAddDrink: $showingAddDrink,
                showingPaywallFromDeepLink: $showingPaywallFromDeepLink,
                showingTodayRecap: $showingTodayRecap
            ))
            #if DEBUG && targetEnvironment(simulator)
            .modifier(ScreenshotRigModifier(selectedTab: $selectedTab, morePath: $morePath, showingWhatsNew: $showingWhatsNew))
            #endif
            .onAppear {
                store.checkBadges(with: badgeStore)
                if preferences.shouldShowWhatsNew {
                    showingWhatsNew = true
                }
            }
    }

    @ViewBuilder
    private var mainContent: some View {
        ZStack {
            if !preferences.hasCompletedOnboarding {
                OnboardingView { firstDrink in
                    if let firstDrink {
                        addDrinkInitialType = firstDrink.type
                        showingAddDrink = true
                    }
                }
            } else {
                VStack(spacing: 0) {
                    OfflineBanner()
                    SyncErrorBanner()

                    TabView(selection: $selectedTab) {
                        Tab("Today", systemImage: "house.fill", value: .today) {
                            HomeView(showingAddDrink: $showingAddDrink)
                        }
                        Tab("Social", systemImage: "person.2.fill", value: .social) {
                            SocialTabView()
                        }
                        Tab("Badges", systemImage: "trophy.fill", value: .badges) {
                            BadgesView()
                        }
                        Tab("Stats", systemImage: "chart.bar.fill", value: .stats) {
                            StatsView()
                        }
                        // Our own More tab: the system one wraps each screen in a second
                        // navigation bar, which doubled the back buttons.
                        Tab("More", systemImage: "ellipsis", value: .more) {
                            MoreTabView(path: $morePath)
                        }
                    }
                    .tint(themeManager.primaryColor)
                    .onChange(of: selectedTab) { _, newTab in
                        TelemetryService.tabSelected(String(describing: newTab))
                    }
                    .sheet(isPresented: $showingAddDrink, onDismiss: {
                        addDrinkInitialType = nil
                        if let celebration = pendingCelebration {
                            pendingCelebration = nil
                            presentedCelebration = celebration
                        }
                    }) {
                        AddDrinkView(initialType: addDrinkInitialType)
                    }
                    .onChange(of: showingAddDrink) { _, isPresented in
                        if isPresented {
                            TelemetryService.addDrinkOpened()
                        }
                    }
                    .sheet(item: $presentedCelebration) { celebration in
                        DrinkLoggedSheet(celebration: celebration)
                    }
                    .onReceive(store.drinkAdded) { entry, photo, visibility in
                        // Only celebrate logs made through the AddDrink sheet;
                        // widget/App Intent quick-adds shouldn't pop UI.
                        guard showingAddDrink else { return }
                        let prefs = activityService.sharingPreferences
                        let willPostGlobally = photo != nil
                            && visibility == .public
                            && prefs.shareDrinkLogs
                            && prefs.showPhotosInFeed
                            && prefs.sharePhotosGlobally
                        pendingCelebration = LoggedDrinkCelebration(
                            entry: entry,
                            photo: photo,
                            visibility: visibility,
                            willPostGlobally: willPostGlobally
                        )
                    }
                }

                badgeToastOverlay
            }
        }
    }

    @ViewBuilder
    private var badgeToastOverlay: some View {
        if showingBadgeToast, let badge = badgeStore.recentlyUnlocked {
            Button(action: dismissBadgeToast) {
                Color.black.opacity(0.4).ignoresSafeArea()
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityLabel("Dismiss badge Toast")

            BadgeUnlockToast(badge: badge, brand: preferences.defaultBrand) {
                dismissBadgeToast()
            } onShare: {
                showingShareSheet = true
            }
            .transition(.scale.combined(with: .opacity))
            .zIndex(100)
        }
    }

    private func dismissBadgeToast() {
        let dismissedBadge = badgeStore.recentlyUnlocked
        showingBadgeToast = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            if let badge = dismissedBadge {
                reviewService.checkForReviewAfterBadge(
                    badgeRarity: badge.rarity,
                    totalBadges: badgeStore.earnedBadges.count
                )
            }
            badgeStore.dismissRecentBadge()
        }
    }
}

// MARK: - ContentView ViewModifiers

private struct ContentViewChangeHandlers: ViewModifier {
    @ObservedObject var badgeStore: BadgeStore
    @ObservedObject var store: DrinkStore
    @ObservedObject var reviewService: ReviewPromptService
    @ObservedObject var milestoneService: MilestoneCardService
    @Binding var showingBadgeToast: Bool
    @Binding var showingMilestoneCard: Bool

    /// Marketing captures shouldn't have celebration popups over the screen.
    private static var isScreenshotRig: Bool {
        #if DEBUG && targetEnvironment(simulator)
        ScreenshotRigModifier.isActive
        #else
        false
        #endif
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: badgeStore.recentlyUnlocked) { _, newBadge in
                if newBadge != nil, !Self.isScreenshotRig {
                    showingBadgeToast = true
                    HapticManager.badgeUnlocked()
                    // Review prompt is deferred to toast dismiss so it doesn't
                    // collide with the celebration UI.
                }
            }
            .onChange(of: store.entries.count) { oldCount, newCount in
                if newCount > oldCount {
                    reviewService.checkForReviewPrompt(
                        totalDrinks: newCount,
                        currentStreak: store.streakDays
                    )
                }
            }
            .onChange(of: store.streakDays) { oldStreak, newStreak in
                if newStreak > oldStreak {
                    reviewService.checkForReviewAfterStreak(streakDays: newStreak)
                }
            }
            .onChange(of: milestoneService.pendingCard) { _, newCard in
                if newCard != nil, !Self.isScreenshotRig {
                    showingMilestoneCard = true
                }
            }
    }
}

private struct ContentViewSheets: ViewModifier {
    @ObservedObject var milestoneService: MilestoneCardService
    @ObservedObject var badgeStore: BadgeStore
    @ObservedObject var preferences: UserPreferences
    @ObservedObject var reviewService: ReviewPromptService
    @Binding var showingMilestoneCard: Bool
    @Binding var showingShareSheet: Bool
    @Binding var showingWhatsNew: Bool
    @Binding var showingPaywallFromDeepLink: Bool
    @Binding var showingTodayRecap: Bool

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showingMilestoneCard) {
                if let card = milestoneService.pendingCard {
                    MilestoneCardPreviewSheet(card: card)
                        .onDisappear {
                            milestoneService.dismissCard()
                            reviewService.checkForReviewAfterPositiveMoment()
                        }
                }
            }
            .sheet(isPresented: $showingShareSheet) {
                if let badge = badgeStore.recentlyUnlocked {
                    ShareBadgeSheet(badge: badge, brand: preferences.defaultBrand)
                }
            }
            .sheet(isPresented: $showingWhatsNew) {
                WhatsNewView()
            }
            .sheet(isPresented: $showingPaywallFromDeepLink) {
                PaywallView()
            }
            .sheet(isPresented: $showingTodayRecap) {
                TodayRecapSheet()
                    .onDisappear {
                        reviewService.checkForReviewAfterPositiveMoment()
                    }
            }
    }
}

private struct ContentViewDeepLinks: ViewModifier {
    @ObservedObject var deepLinkHandler: DeepLinkHandler
    @State private var deepLinkedWrapped: WrappedYearItem?
    @Binding var selectedTab: ContentView.RootTab
    @Binding var morePath: [MoreDestination]
    @Binding var showingAddDrink: Bool
    @Binding var showingPaywallFromDeepLink: Bool
    @Binding var showingTodayRecap: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: deepLinkHandler.shouldNavigateToAddFriend) { _, shouldNavigate in
                if shouldNavigate {
                    selectedTab = .social
                }
            }
            .onChange(of: deepLinkHandler.shouldNavigateToAddDrink) { _, shouldNavigate in
                if shouldNavigate {
                    showingAddDrink = true
                    deepLinkHandler.clearPendingNavigation()
                }
            }
            .onChange(of: deepLinkHandler.shouldNavigateToStats) { _, shouldNavigate in
                if shouldNavigate {
                    selectedTab = .stats
                    deepLinkHandler.clearPendingNavigation()
                }
            }
            .onChange(of: deepLinkHandler.shouldNavigateToBadges) { _, shouldNavigate in
                if shouldNavigate {
                    selectedTab = .badges
                    deepLinkHandler.clearPendingNavigation()
                }
            }
            .onChange(of: deepLinkHandler.shouldNavigateToStateCans) { _, shouldNavigate in
                if shouldNavigate {
                    selectedTab = .more
                    morePath = [.cans]
                    deepLinkHandler.clearPendingNavigation()
                }
            }
            .onChange(of: deepLinkHandler.shouldShowPaywall) { _, shouldShow in
                if shouldShow {
                    showingPaywallFromDeepLink = true
                    deepLinkHandler.clearPendingNavigation()
                }
            }
            .onChange(of: deepLinkHandler.shouldShowTodayRecap) { _, shouldShow in
                if shouldShow {
                    selectedTab = .today
                    showingTodayRecap = true
                    deepLinkHandler.clearPendingNavigation()
                }
            }
            .onChange(of: deepLinkHandler.pendingWrappedYear) { _, year in
                if let year {
                    selectedTab = .today
                    deepLinkedWrapped = WrappedYearItem(year: year)
                    TelemetryService.wrappedOpened(year: year, source: "deeplink")
                    deepLinkHandler.clearPendingNavigation()
                }
            }
            .fullScreenCover(item: $deepLinkedWrapped) { item in
                WrappedContainerView(year: item.year)
            }
            .onChange(of: deepLinkHandler.shouldNavigateToGlobalFeed) { _, shouldNavigate in
                if shouldNavigate {
                    // SocialMainView finishes the routing (Feed section, Global
                    // scope) and clears the flag once it has.
                    selectedTab = .social
                }
            }
    }
}

#if DEBUG
#Preview {
    ContentView().withPreviewEnvironment()
}
#endif

// MARK: - More tab

enum MoreDestination: Hashable {
    case cans, history, guide, settings
}

struct MoreTabView: View {
    @Binding var path: [MoreDestination]
    @EnvironmentObject private var purchaseService: PurchaseService

    var body: some View {
        NavigationStack(path: $path) {
            List {
                row(.cans, title: "Cans", systemImage: "flag.checkered")
                row(.history, title: "History", systemImage: "clock.fill")
                row(.guide, title: "Restaurant Guide", systemImage: "fork.knife")
                row(.settings, title: "Settings", systemImage: "gearshape.fill")
            }
            .navigationTitle("More")
            .navigationDestination(for: MoreDestination.self) { destination in
                switch destination {
                case .cans: StateCansView(isPushed: true)
                case .history: HistoryView(isPushed: true)
                case .guide: RestaurantGuideView()
                case .settings: SettingsView(hidesDoneButton: true)
                }
            }
        }
    }

    private func row(_ destination: MoreDestination, title: String, systemImage: String, isPro: Bool = false) -> some View {
        NavigationLink(value: destination) {
            Label {
                HStack {
                    Text(title).fontWeight(.medium)
                    if isPro && !purchaseService.isPremium { ProTag() }
                }
            } icon: {
                Image(systemName: systemImage).foregroundStyle(Color.dietCokeRed)
            }
        }
    }
}

/// Wraps content in a NavigationStack only when it isn't already inside one.
struct OwnNavigationStack<Content: View>: View {
    let enabled: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        if enabled {
            NavigationStack { content() }
        } else {
            content()
        }
    }
}
