import SwiftUI
import MapKit

// MARK: - Full map

/// Full-screen guide map. Free around you; Pro adds the Allies/Imposters filter
/// and browsing anywhere else (another city, before a trip).
struct GuideMapView: View {
    let center: CLLocationCoordinate2D?
    @StateObject private var guide = RestaurantGuideService.shared
    @EnvironmentObject private var purchaseService: PurchaseService
    @State private var filter: Filter = .all
    @State private var selected: GuideCandidate?
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var viewCenter: CLLocationCoordinate2D?
    @State private var outsideFreeArea = false
    @State private var showingPaywall = false

    /// How far from you free users can load places.
    private static let freeRadiusM: Double = 40_000

    enum Filter: String, CaseIterable, Identifiable {
        case all = "All", allies = "Allies", imposters = "Imposters"
        var id: String { rawValue }
    }

    private var places: [GuideCandidate] {
        guard let point = viewCenter ?? center else { return [] }
        return guide.candidates(near: point, limit: 200).filter { c in
            switch filter {
            case .all: return true
            case .allies: return c.verdict.verdict == .ally
            case .imposters: return c.verdict.verdict == .imposter
            }
        }
    }

    var body: some View {
        Map(position: $position, selection: $selected) {
            UserAnnotation()
            ForEach(places) { c in
                let verdict = c.verdict.verdict
                Marker(c.name, systemImage: verdict.icon, coordinate: c.coordinate)
                    .tint(verdict.tint)
                    .tag(c)
            }
        }
        .mapControls { MapUserLocationButton() }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 8) {
                Picker("Show", selection: filterBinding) {
                    ForEach(Filter.allCases) { f in
                        Text(purchaseService.isPremium || f == .all ? f.rawValue : "\(f.rawValue) 🔒").tag(f)
                    }
                }
                .pickerStyle(.segmented)
                if outsideFreeArea && !purchaseService.isPremium {
                    Button {
                        showingPaywall = true
                        TelemetryService.proGateTapped(ProFeature.allyMap.rawValue)
                    } label: {
                        Label("Browse other cities with Pro", systemImage: "lock.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.dietCokeRed))
                            .foregroundStyle(.white)
                    }
                }
            }
            .padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            let point = context.region.center
            let far = center.map { RestaurantGuideService.distance($0, point) > Self.freeRadiusM } ?? false
            outsideFreeArea = far
            guard purchaseService.isPremium || !far else { return }
            viewCenter = point
            Task {
                await guide.loadNearby(around: point, radiusM: max(context.region.span.latitudeDelta * 111_000, 2000))
                await guide.loadRestaurants(around: point, radiusM: min(max(context.region.span.latitudeDelta * 55_000, 800), 5000))
            }
        }
        .navigationTitle("Guide Map")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selected) { c in
            NavigationStack {
                PlaceDetailView(candidate: c)
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView(highlight: .allyMap)
        }
        .task {
            await guide.loadChains()
            if let center {
                position = .region(MKCoordinateRegion(center: center, latitudinalMeters: 4000, longitudinalMeters: 4000))
                await guide.loadAround(center)
            }
        }
    }

    /// Filters are Pro: picking one without Pro shows the paywall instead.
    private var filterBinding: Binding<Filter> {
        Binding(
            get: { filter },
            set: { newValue in
                if newValue == .all || purchaseService.isPremium {
                    filter = newValue
                } else {
                    showingPaywall = true
                    TelemetryService.proGateTapped(ProFeature.allyMap.rawValue)
                }
            }
        )
    }
}

// MARK: - My Reports (Pro)

struct MyGuideReportsView: View {
    @StateObject private var guide = RestaurantGuideService.shared
    @State private var reports: [MyPlaceReport] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        List {
            if isLoading {
                ProgressView()
            } else if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            } else if reports.isEmpty {
                Text("You haven't reported a restaurant yet.").foregroundStyle(.secondary)
            }
            ForEach(reports) { report in
                HStack(spacing: 12) {
                    VerdictIcon(verdict: report.claimedDietCoke ? .imposter : PlaceVerdict.from(pour: report.pour), size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(report.name).font(.body.weight(.semibold))
                        Text("\(report.pour.title) · \(report.updatedAt.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let note = report.note {
                            Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
            }
        }
        .navigationTitle("My Reports")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                reports = try await guide.myReports()
            } catch {
                errorMessage = "Couldn't load your reports."
            }
            isLoading = false
        }
    }
}
