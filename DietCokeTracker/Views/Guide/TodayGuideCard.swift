import SwiftUI
import CoreLocation

/// Today → "You're at McDonald's · Usually Diet Coke [Real Diet Coke] [Something else]".
/// Shows only when location is already allowed (it never asks from Today), you're
/// standing in a restaurant you haven't reported, and you haven't hidden it today.
struct TodayGuideCard: View {
    @StateObject private var guide = RestaurantGuideService.shared
    @StateObject private var location = GuideLocation()
    @Environment(\.scenePhase) private var scenePhase
    /// "placeID|2026-12-16": hidden for that place, for that day.
    @AppStorage("todayGuideDismissed") private var dismissed = ""

    private var isScreenshotMode: Bool {
        #if DEBUG
        // A fake guide location means you're testing this card, so show it.
        UserDefaults.standard.bool(forKey: "screenshotDemo") && GuideLocation.fakeCoordinate == nil
        #else
        false
        #endif
    }

    private var here: GuideCandidate? {
        guard location.isAuthorized, let c = location.coordinate,
              let place = guide.here(at: c), place.place?.myPour == nil,
              dismissed != Self.key(place) else { return nil }
        return place
    }

    var body: some View {
        // A real (zero-height when empty) container, so the loading below always runs.
        VStack(spacing: 0) {
            if !isScreenshotMode, let here {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Restaurant Guide", systemImage: "fork.knife")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.dietCokeRed)
                        Spacer()
                        Button {
                            withAnimation { dismissed = Self.key(here) }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Hide for today")
                    }
                    HereCard(candidate: here)
                }
                .padding(16)
                .background(Color.dietCokeCardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, 20)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: here?.id)
        .task {
            guard !isScreenshotMode, location.isAuthorized else { return }
            await guide.loadChains()
            location.refreshIfAuthorized()
            if let c = location.coordinate { await guide.loadAround(c) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { location.refreshIfAuthorized() }
        }
        .onChange(of: location.coordinate?.latitude) { _, _ in
            guard let c = location.coordinate else { return }
            Task { await guide.loadAround(c) }
        }
    }

    private static func key(_ place: GuideCandidate) -> String {
        "\(place.id)|\(Date.now.formatted(.iso8601.year().month().day()))"
    }
}
