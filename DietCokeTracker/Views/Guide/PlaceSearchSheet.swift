import SwiftUI
import MapKit

/// Search any restaurant by name, near you or anywhere, and pick one.
struct PlaceSearchSheet: View {
    var near: CLLocationCoordinate2D?
    var onPick: (GuideCandidate) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var guide = RestaurantGuideService.shared
    @State private var query = ""
    @State private var results: [GuideCandidate] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).count < 2 {
                    Text("Type a restaurant name, like \"Chick-fil-A\" or \"Sonic Main St\".")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if isSearching && results.isEmpty {
                    HStack { ProgressView(); Text("Searching…").foregroundStyle(.secondary) }
                } else if results.isEmpty {
                    Text("No restaurants found for \"\(query)\".").foregroundStyle(.secondary)
                }
                ForEach(results.map(guide.resolve)) { candidate in
                    Button {
                        onPick(candidate)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            GuideRow(candidate: candidate, from: near)
                            if let address = candidate.address {
                                Text(address).font(.caption).foregroundStyle(.secondary).padding(.leading, 48)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Where From?")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search restaurants")
            .onChange(of: query) { _, text in schedule(text) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .task { await guide.loadChains() }
        }
    }

    private func schedule(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { results = []; return }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            isSearching = true
            defer { isSearching = false }
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = trimmed
            request.resultTypes = .pointOfInterest
            request.pointOfInterestFilter = RestaurantGuideService.poiFilter
            if let near {
                request.region = MKCoordinateRegion(center: near, latitudinalMeters: 30_000, longitudinalMeters: 30_000)
            }
            let response = try? await MKLocalSearch(request: request).start()
            guard !Task.isCancelled else { return }
            results = response?.mapItems.prefix(25).map(GuideCandidate.init(mapItem:)) ?? []
            if let first = results.first {
                // Pick up reports around the results so they show what they pour.
                await guide.loadNearby(around: first.coordinate)
            }
        }
    }
}
