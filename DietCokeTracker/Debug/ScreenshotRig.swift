//
//  ScreenshotRig.swift
//  FridgeCig
//
//  Marketing capture rig (DEBUG simulator builds only). Launch arguments set up a
//  screen without taps, so ~/Developer/insta-scheduler can capture fresh
//  screenshots every week:
//
//      xcrun simctl launch booted co.brevinb.fridgecig -screenshotDemo YES -tab badges
//
//      -screenshotDemo YES   skip onboarding and What's New, load the curated
//                            ScreenshotDataManager data (14-day streak, badges,
//                            friends, activity)
//      -tab NAME             today | social | badges | cans | stats | history | settings
//                            (also works without -screenshotDemo, on real data)
//      -wrappedDemo SLIDE    open Wrapped on sample data, paused on SLIDE
//                            (intro, total, volume, ... summary; see WrappedSlide)
//      -wrappedAutoplay YES  let Wrapped play by itself (for screen recordings)
//      -samplePrices YES     fill in sample drink prices for Stats → Spending
//      -autoScroll 1400      for screen recordings: after -autoScrollDelay seconds
//                            (default 6), scroll the screen down by that many points
//                            over -autoScrollTime seconds (default 5)
//

#if DEBUG && targetEnvironment(simulator)
import SwiftUI

struct ScreenshotRigModifier: ViewModifier {
    @EnvironmentObject private var store: DrinkStore
    @EnvironmentObject private var badgeStore: BadgeStore
    @EnvironmentObject private var activityService: ActivityFeedService
    @EnvironmentObject private var friendService: FriendConnectionService
    @EnvironmentObject private var preferences: UserPreferences

    @Binding var selectedTab: ContentView.RootTab
    @Binding var morePath: [MoreDestination]
    @Binding var showingWhatsNew: Bool
    @State private var didRun = false
    @State private var wrappedDemo: YearWrapped?
    @State private var paywallDemo = false

    static var isActive: Bool {
        UserDefaults.standard.bool(forKey: "screenshotDemo")
    }

    func body(content: Content) -> some View {
        content
        .fullScreenCover(item: $wrappedDemo) { wrapped in
            let slide = UserDefaults.standard.string(forKey: "wrappedDemo").flatMap(WrappedSlide.init(rawValue:))
            WrappedStoryView(wrapped: wrapped, startAt: slide, 
                             autoplay: UserDefaults.standard.bool(forKey: "wrappedAutoplay"))
        }
        .sheet(isPresented: $paywallDemo) {
            // -paywall spending|insights|recaps|allyMap|appIcons|any
            let key = UserDefaults.standard.string(forKey: "paywall")
            PaywallView(highlight: ProFeature.allCases.first { "\($0)" == key })
        }
        .task {
            BridgeSelfTest.runIfRequested()
            // Real data, but still open a tab (for testing on a simulator).
            if !Self.isActive, !didRun,
               let (tab, page) = UserDefaults.standard.string(forKey: "tab").flatMap(Self.tab(named:)) {
                didRun = true
                selectedTab = tab
                morePath = page.map { [$0] } ?? []
                return
            }
            guard Self.isActive, !didRun else { return }
            didRun = true
            preferences.hasCompletedOnboarding = true
            preferences.lastSeenVersion = preferences.currentAppVersion
            showingWhatsNew = false
            ScreenshotDataManager.shared.populateScreenshotData(
                drinkStore: store,
                badgeStore: badgeStore,
                activityService: activityService,
                friendService: friendService
            )
            if UserDefaults.standard.bool(forKey: "strayDemo") {
                let before = store.todayCount
                store.addDrink(type: .regularCan, brand: .regularCoke, visibility: .onlyMe)
                print("FC-RIG: regular coke logged, today \(before) -> \(store.todayCount), strays \(store.strayCount)")
            }
            store.checkBadges(with: badgeStore)
            // Sample prices, so Stats → Spending has something to add up (needs -simulatePremium YES).
            if UserDefaults.standard.bool(forKey: "samplePrices") {
                let prices: [DrinkType: Double] = [
                    .miniCan: 0.75, .regularCan: 0.99, .tallCan: 1.99, .bottle20oz: 2.49,
                    .mcdonaldsMedium: 1.79, .mcdonaldsLarge: 1.99, .chickfilaMedium: 2.29, .chickfilaLarge: 2.59,
                    .fountainMedium: 1.99, .fountainLarge: 2.49,
                ]
                for (type, price) in prices { PriceBook.shared.setPrice(price, for: type) }
            }
            print("FC-RIG: relapse badge unlocked: \(badgeStore.isUnlocked(Badge.relapseID)), earned \(badgeStore.earnedCount)/\(badgeStore.totalCount)")
            if let (tab, page) = UserDefaults.standard.string(forKey: "tab").flatMap(Self.tab(named:)) {
                selectedTab = tab
                morePath = page.map { [$0] } ?? []
            }
            if UserDefaults.standard.string(forKey: "wrappedDemo") != nil {
                wrappedDemo = WrappedSampleData.make()
            }
            if UserDefaults.standard.string(forKey: "paywall") != nil {
                paywallDemo = true
            }
            print("FC-RIG: screenshot demo ready, tab=\(selectedTab)")
            await Self.autoScroll()
        }
    }

    /// Scrolls the tallest vertical scroll view on screen, easing in and out.
    private static func autoScroll() async {
        let defaults = UserDefaults.standard
        let distance = defaults.double(forKey: "autoScroll")
        guard distance > 0 else { return }
        let delay = defaults.double(forKey: "autoScrollDelay")
        let time = defaults.double(forKey: "autoScrollTime")
        let duration = time > 0 ? time : 5
        try? await Task.sleep(for: .seconds(delay > 0 ? delay : 6))

        func scrollViews(in view: UIView) -> [UIScrollView] {
            ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews)
        }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        let candidates = windows.flatMap(scrollViews).filter {
            $0.window != nil && $0.bounds.height > 300 && $0.contentSize.height > $0.bounds.height
        }
        guard let target = candidates.max(by: { $0.contentSize.height < $1.contentSize.height }) else {
            print("FC-RIG: nothing to scroll")
            return
        }
        let start = target.contentOffset.y
        let end = min(start + distance, target.contentSize.height - target.bounds.height + target.adjustedContentInset.bottom)
        let began = CACurrentMediaTime()
        while true {
            let t = min((CACurrentMediaTime() - began) / duration, 1)
            target.contentOffset.y = start + (end - start) * (t * t * (3 - 2 * t))
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(8))
        }
    }

    /// Cans, History and Settings live inside the More tab.
    private static func tab(named name: String) -> (ContentView.RootTab, MoreDestination?)? {
        switch name.lowercased() {
        case "today": (.today, nil)
        case "social": (.social, nil)
        case "badges": (.badges, nil)
        case "stats": (.stats, nil)
        case "more": (.more, nil)
        case "cans": (.more, .cans)
        case "history": (.more, .history)
        case "guide": (.more, .guide)
        case "settings": (.more, .settings)
        default: nil
        }
    }
}
#endif
