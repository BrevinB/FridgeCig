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
            WrappedStoryView(wrapped: wrapped, startAt: slide, autoplay: false)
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
            store.checkBadges(with: badgeStore)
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
