import SwiftUI
import MapKit

/// Add Drink → "Where from?" for fountain drinks. Picking a restaurant saves it on
/// the drink and, for a Diet Coke, can verify the place in the Restaurant Guide.
struct WhereFromSection: View {
    let type: DrinkType
    let brand: BeverageBrand
    /// Picking a place for a drink you had earlier shouldn't jump to where you are now.
    let isNow: Bool
    @Binding var selectedPlace: GuideCandidate?
    @Binding var verifyPlace: Bool

    @StateObject private var guide = RestaurantGuideService.shared
    @StateObject private var location = GuideLocation()
    @State private var didAutoSelect = false
    @State private var showingSearch = false

    /// Chain sizes (McDonald's, Chick-fil-A, Sonic) only suggest that chain.
    private var chainID: String? {
        switch type.category {
        case .mcdonalds: return "mcdonalds"
        case .chickfila: return "chick-fil-a"
        case .sonic: return "sonic"
        default: return nil
        }
    }

    private var suggestions: [GuideCandidate] {
        guard let c = location.coordinate else { return [] }
        return guide.candidates(near: c, limit: 40)
            .filter { chainID == nil || $0.chain?.id == chainID }
            .filter { $0.distance(from: c) < 2000 }
            .prefix(8)
            .map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundColor(.dietCokeRed)
                Text("Where from?")
                    .font(.headline)
                    .foregroundColor(.dietCokeCharcoal)
                Text("Optional")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    searchChip
                    // A searched pick that isn't nearby still shows, selected.
                    if let picked = selectedPlace, !suggestions.contains(where: { $0.id == picked.id }) {
                        chip(picked)
                    }
                    ForEach(suggestions) { place in
                        chip(place)
                    }
                    if !location.isAuthorized && !location.isDenied {
                        Button {
                            location.request()
                        } label: {
                            Label("Near me", systemImage: "location.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Capsule().stroke(Color.secondary.opacity(0.25), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    } else if location.isAuthorized && suggestions.isEmpty && (location.coordinate == nil || guide.isLoading) {
                        ProgressView().padding(.horizontal, 8)
                    }
                }
            }
            Text(location.isDenied
                 ? "Search for a restaurant, or turn on location in Settings to see the ones near you."
                 : "Pick where you got it, or search any restaurant.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let place = selectedPlace, brand == .dietCoke {
                Toggle(isOn: $verifyPlace) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Verify real Diet Coke here")
                            .font(.subheadline.weight(.semibold))
                        Text("Tells the Restaurant Guide that \(place.name) pours the real thing. Only the place is shared, not your drink.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(.green)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.dietCokeCardBackground)
        .cornerRadius(12)
        .task {
            await guide.loadChains()
            location.refreshIfAuthorized()
            if let c = location.coordinate {
                await guide.loadAround(c)
                autoSelectIfObvious(near: c)
            }
        }
        .onChange(of: location.coordinate?.latitude) { _, _ in
            guard let c = location.coordinate else { return }
            Task {
                await guide.loadAround(c)
                autoSelectIfObvious(near: c)
            }
        }
        .onChange(of: type) { _, _ in
            // A different chain's size: drop a pick that no longer fits.
            if let picked = selectedPlace, let chainID, picked.chain?.id != chainID { selectedPlace = nil }
            if let c = location.coordinate { autoSelectIfObvious(near: c) }
        }
    }

    /// Logging a McDonald's size while standing in a McDonald's: pick it for you.
    private func autoSelectIfObvious(near c: CLLocationCoordinate2D) {
        guard isNow, selectedPlace == nil, !didAutoSelect, chainID != nil,
              let first = suggestions.first, first.distance(from: c) < 150 else { return }
        selectedPlace = first
        didAutoSelect = true
    }

    private var searchChip: some View {
        Button {
            showingSearch = true
        } label: {
            Label("Search", systemImage: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Capsule().fill(Color.secondary.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingSearch) {
            PlaceSearchSheet(near: location.coordinate) { picked in
                selectedPlace = picked
            }
        }
    }

    private func chip(_ place: GuideCandidate) -> some View {
        let selected = selectedPlace?.id == place.id
        let verdict = place.verdict.verdict
        return Button {
            selectedPlace = selected ? nil : place
        } label: {
            HStack(spacing: 6) {
                Image(systemName: verdict.icon)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(selected ? .white : verdict.tint)
                VStack(alignment: .leading, spacing: 0) {
                    Text(place.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if let c = location.coordinate {
                        Text(GuideRow.distance(place.distance(from: c)))
                            .font(.caption2)
                            .opacity(0.8)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(selected ? Color.dietCokeRed : Color(.systemBackground)))
            .overlay(Capsule().stroke(selected ? Color.clear : Color.secondary.opacity(0.25), lineWidth: 1))
            .foregroundStyle(selected ? .white : .primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
