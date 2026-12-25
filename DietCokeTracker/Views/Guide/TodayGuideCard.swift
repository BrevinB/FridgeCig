import SwiftUI
import CoreLocation

/// Today → "You're at McDonald's · Usually Diet Coke [Real Diet Coke] [Something else]".
/// Shows when location is allowed, you're standing in a restaurant you haven't
/// reported, and you haven't hidden it today. Before location has been decided, it
/// offers to turn this on: iOS only asks after a tap, never on its own from Today.
struct TodayGuideCard: View {
    @StateObject private var guide = RestaurantGuideService.shared
    @StateObject private var location = GuideLocation()
    @EnvironmentObject private var store: DrinkStore
    @Environment(\.scenePhase) private var scenePhase
    /// "placeID|2026-12-16": hidden for that place, for that day.
    @AppStorage("todayGuideDismissed") private var dismissed = ""
    /// Hiding the invite is for good.
    @AppStorage("todayGuideInviteDismissed") private var inviteDismissed = false
    /// Tapped the invite just now, so confirm it worked even when not at a restaurant.
    @State private var justAsked = false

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

    /// Not for brand-new people: let them log a few drinks first.
    private var showsInvite: Bool {
        location.status == .notDetermined && GuideLocation.fakeCoordinate == nil
            && !inviteDismissed && store.entries.count >= 3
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
            } else if !isScreenshotMode, showsInvite {
                invite
            } else if !isScreenshotMode, justAsked, location.isAuthorized {
                Label("You're set. Open FridgeCig at a restaurant and it'll show up here.", systemImage: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color.dietCokeCardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.top, 20)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: here?.id)
        .animation(.easeInOut(duration: 0.25), value: showsInvite)
        // Runs again once location is allowed, here or from the guide.
        .task(id: location.isAuthorized) {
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

    private var invite: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Restaurant Guide", systemImage: "fork.knife")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.dietCokeRed)
                Spacer()
                Button {
                    inviteDismissed = true
                    TelemetryService.guideInvite("dismissed")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Eating out?").font(.headline)
                Text("See right here if the restaurant you're in pours real Diet Coke. Uses your location while the app is open.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                justAsked = true
                TelemetryService.guideInvite("tapped")
                location.request()
            } label: {
                Label("Use My Location", systemImage: "location.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.dietCokeRed)
        }
        .padding(16)
        .background(Color.dietCokeCardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.top, 20)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private static func key(_ place: GuideCandidate) -> String {
        "\(place.id)|\(Date.now.formatted(.iso8601.year().month().day()))"
    }
}
