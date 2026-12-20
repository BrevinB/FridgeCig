import SwiftUI
import MapKit

/// More → Restaurant Guide. A map of what nearby places pour, the place you're
/// standing in with one-tap verify, and everything around you. Free; Pro adds
/// map filters, browsing other cities and your report history.
struct RestaurantGuideView: View {
    @StateObject private var guide = RestaurantGuideService.shared
    @StateObject private var location = GuideLocation()
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var purchaseService: PurchaseService
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("guideIntroDismissed") private var introDismissed = false

    @State private var query = ""
    @State private var results: [GuideCandidate] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?
    @State private var selectedPin: GuideCandidate?
    @State private var openedPin: GuideCandidate?
    @State private var somethingElseFor: GuideCandidate?
    @State private var showingFullMap = false
    @State private var showingPaywall = false
    @State private var previewPosition: MapCameraPosition = .userLocation(fallback: .automatic)

    private var center: CLLocationCoordinate2D? { location.coordinate }

    var body: some View {
        let around = center.map { guide.candidates(near: $0) } ?? []
        let here = center.flatMap { guide.here(at: $0) }
        List {
            if query.isEmpty {
                Section {
                    mapPreview(around)
                        .listRowInsets(EdgeInsets())
                } footer: {
                    GuideLegend().padding(.top, 4)
                }

                if let here {
                    Section { HereCard(candidate: here) }
                }

                if !introDismissed {
                    Section { introRow }
                }

                nearbySection(around.filter { $0.id != here?.id })

                Section {
                    if purchaseService.isPremium {
                        NavigationLink {
                            MyGuideReportsView()
                        } label: {
                            Label("My Reports", systemImage: "list.bullet.clipboard")
                        }
                    } else {
                        Button {
                            showingPaywall = true
                            TelemetryService.proGateTapped(ProFeature.allyMap.rawValue)
                        } label: {
                            HStack {
                                Label("My Reports", systemImage: "list.bullet.clipboard")
                                    .foregroundStyle(.primary)
                                Spacer()
                                ProTag()
                            }
                        }
                    }
                }
            } else {
                searchResultsSection
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(themeManager.backgroundColor(for: colorScheme).ignoresSafeArea())
        .navigationTitle("Restaurant Guide")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search any restaurant")
        .onChange(of: query) { _, newValue in scheduleSearch(newValue) }
        .task {
            TelemetryService.guideOpened(source: "more")
            await guide.loadChains()
            location.request()
        }
        .onAppear {
            // Coming back from the full map, which may have loaded another area.
            if let c = location.coordinate { Task { await guide.loadAround(c) } }
        }
        .onChange(of: location.coordinate?.latitude) { _, _ in
            guard let c = location.coordinate else { return }
            previewPosition = .region(MKCoordinateRegion(center: c, latitudinalMeters: 1000, longitudinalMeters: 1000))
            Task { await guide.loadAround(c) }
        }
        .refreshable {
            location.refreshIfAuthorized()
            if let c = location.coordinate { await guide.loadAround(c, force: true) }
        }
        .onChange(of: selectedPin) { _, pin in
            // Tapping a pin opens the place; clear the selection so the same pin works twice.
            guard let pin else { return }
            openedPin = pin
            selectedPin = nil
        }
        .navigationDestination(item: $openedPin) { PlaceDetailView(candidate: $0) }
        .navigationDestination(isPresented: $showingFullMap) { GuideMapView(center: center) }
        .sheet(item: $somethingElseFor) { SomethingElseSheet(candidate: $0, source: "swipe") }
        .sheet(isPresented: $showingPaywall) { PaywallView(highlight: .allyMap) }
    }

    // MARK: Map

    private func mapPreview(_ places: [GuideCandidate]) -> some View {
        Map(position: $previewPosition, interactionModes: [], selection: $selectedPin) {
            UserAnnotation()
            // Only places we know something about; the list below has the rest.
            ForEach(places.filter { $0.verdict.verdict != .unknown }) { c in
                let verdict = c.verdict.verdict
                Marker(c.name, systemImage: verdict.icon, coordinate: c.coordinate)
                    .tint(verdict.tint)
                    .tag(c)
            }
        }
        .frame(height: 260)
        .overlay(alignment: .topTrailing) {
            Button {
                showingFullMap = true
            } label: {
                Label("Full Map", systemImage: "arrow.up.left.and.arrow.down.right")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.regularMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(10)
        }
        .overlay {
            if location.isDenied {
                Text("Turn on location in Settings to see places near you. Search still works.")
                    .font(.footnote.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .padding()
            }
        }
    }

    // MARK: Sections

    private var introRow: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "fork.knife.circle.fill")
                .font(.system(size: 28))
                .foregroundStyle(Color.dietCokeRed)
            VStack(alignment: .leading, spacing: 4) {
                Text("Real Diet Coke, or an imposter?")
                    .font(.subheadline.weight(.bold))
                Text("See what places near you pour before you order. Been somewhere? Tap Real Diet Coke or Something else to verify it for everyone. Faded pins are chain defaults nobody has checked yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button {
                withAnimation { introDismissed = true }
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func nearbySection(_ places: [GuideCandidate]) -> some View {
        Section {
            if location.isDenied {
                Text("Search for a restaurant above to see what it pours.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if center == nil || (places.isEmpty && guide.isLoading) {
                HStack { ProgressView(); Text("Finding places near you…").foregroundStyle(.secondary) }
            } else if places.isEmpty {
                Text("No restaurants found nearby. Search for one above.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(places.prefix(40)) { place in
                    row(place)
                }
            }
            if let error = guide.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("Near You")
        } footer: {
            if !places.isEmpty {
                Text("Swipe right on a place to verify real Diet Coke, or left if they poured something else.")
            }
        }
    }

    @ViewBuilder
    private var searchResultsSection: some View {
        Section {
            if isSearching && results.isEmpty {
                HStack { ProgressView(); Text("Searching…").foregroundStyle(.secondary) }
            } else if results.isEmpty {
                Text(query.count < 2 ? "Keep typing…" : "No restaurants found for \"\(query)\".").foregroundStyle(.secondary)
            }
            ForEach(results.map(guide.resolve)) { candidate in
                row(candidate)
            }
        }
    }

    private func row(_ candidate: GuideCandidate) -> some View {
        NavigationLink {
            PlaceDetailView(candidate: candidate)
        } label: {
            GuideRow(candidate: candidate, from: center)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                Task { await quickVerify(candidate) }
            } label: {
                Label("Real Diet Coke", systemImage: "checkmark.seal.fill")
            }
            .tint(.green)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                somethingElseFor = candidate
            } label: {
                Label("Something else", systemImage: "xmark.seal")
            }
            .tint(.blue)
        }
    }

    private func quickVerify(_ candidate: GuideCandidate) async {
        do {
            try await guide.submitReport(for: candidate, pour: .dietCoke, source: "swipe")
            HapticManager.success()
        } catch {
            guide.errorMessage = "Couldn't save that. Check your connection and try again."
        }
    }

    // MARK: Search

    private func scheduleSearch(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { results = []; return }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await search(trimmed)
        }
    }

    private func search(_ text: String) async {
        isSearching = true
        defer { isSearching = false }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = RestaurantGuideService.poiFilter
        if let c = center {
            request.region = MKCoordinateRegion(center: c, latitudinalMeters: 30_000, longitudinalMeters: 30_000)
        }
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard !Task.isCancelled else { return }
            results = response.mapItems.prefix(25).map(GuideCandidate.init(mapItem:))
            // Pull reports around the results too, so matches show their counts.
            if center == nil, let first = results.first {
                await guide.loadNearby(around: first.coordinate)
            }
        } catch {
            if !Task.isCancelled { results = [] }
        }
    }
}
