import Foundation
import Combine
import CoreLocation
import MapKit
import SwiftUI
import Supabase

// MARK: - Model

/// What came out of the tap when you ordered a Diet Coke. Matches `public.diet_pour`.
enum DietPour: String, Codable, CaseIterable, Identifiable {
    case dietCoke, dietPepsi, otherDiet, noDiet

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dietCoke: return "Real Diet Coke"
        case .dietPepsi: return "Diet Pepsi"
        case .otherDiet: return "Another diet cola"
        case .noDiet: return "No diet cola"
        }
    }

    /// "Usually Diet Pepsi", "Switching to Diet Coke".
    var shortTitle: String {
        switch self {
        case .dietCoke: return "Diet Coke"
        case .dietPepsi: return "Diet Pepsi"
        case .otherDiet: return "another diet cola"
        case .noDiet: return "no diet cola"
        }
    }

    var detail: String {
        switch self {
        case .dietCoke: return "The real thing."
        case .dietPepsi: return "Pepsi fountain, or Pepsi Zero."
        case .otherDiet: return "Store brand, RC, or something they wouldn't name."
        case .noDiet: return "Nothing diet on the menu."
        }
    }

    var icon: String {
        switch self {
        case .dietCoke: return "checkmark.seal.fill"
        case .dietPepsi: return "xmark.seal.fill"
        case .otherDiet: return "questionmark.circle.fill"
        case .noDiet: return "nosign"
        }
    }
}

/// A chain's usual pour, used for locations nobody has reported yet.
struct GuideChain: Decodable, Identifiable {
    let id: String
    let name: String
    let aliases: [String]
    let defaultPour: DietPour
    let confidence: String?
    let sourceURL: String?
    let checkedOn: String?
    let note: String?
    let switchPour: DietPour?
    let switchStarts: String?
    let switchEnds: String?

    enum CodingKeys: String, CodingKey {
        case id, name, aliases, confidence, note
        case defaultPour = "default_pour"
        case sourceURL = "source_url"
        case checkedOn = "checked_on"
        case switchPour = "switch_pour"
        case switchStarts = "switch_starts"
        case switchEnds = "switch_ends"
    }

    /// What the chain pours today, or that it's mid-switch (locations vary).
    enum Status: Equatable {
        case pour(DietPour)
        case switching(from: DietPour, to: DietPour)
    }

    func status(on date: Date = .now) -> Status {
        guard let to = switchPour, let start = Self.day(switchStarts), date >= start else {
            return .pour(defaultPour)
        }
        if let end = Self.day(switchEnds), date > end { return .pour(to) }
        return .switching(from: defaultPour, to: to)
    }

    var switchStartDate: Date? { Self.day(switchStarts) }
    var isLowConfidence: Bool { confidence == "low" }

    /// Postgres `date` ("2027-01-01") as the start of that day, local time.
    static func day(_ s: String?) -> Date? {
        guard let s else { return nil }
        let parts = s.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Lower-case ASCII letters and digits only ("McDonald’s" → "mcdonalds"). Same rule as the server.
    static func squash(_ s: String) -> String {
        String(String.UnicodeScalarView(s.lowercased().unicodeScalars.filter {
            ("a"..."z").contains($0) || ("0"..."9").contains($0)
        }))
    }

    /// The place name's first one or more whole words must equal the chain name or an
    /// alias, so "AMC Dine-In" matches AMC but "Amchi Grill" doesn't. Mirrors
    /// `private.match_chain` on the server.
    func matches(_ placeName: String) -> Bool {
        let targets = Set(([name] + aliases).map(Self.squash).filter { !$0.isEmpty })
        let words = placeName.lowercased().split(whereSeparator: \.isWhitespace).prefix(6)
        var prefix = ""
        for word in words {
            prefix += Self.squash(String(word))
            if targets.contains(prefix) { return true }
        }
        return false
    }
}

/// A reported place with per-pour counts. Row of `nearby_places`.
struct GuidePlace: Decodable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let address: String?
    let latitude: Double
    let longitude: Double
    let chainID: String?
    let chainName: String?
    let chainDefault: DietPour?
    let dietCokeCount: Int
    let dietPepsiCount: Int
    let otherDietCount: Int
    let noDietCount: Int
    let imposterCount: Int
    let reportCount: Int
    let lastReportAt: Date?
    let myPour: DietPour?
    let distanceM: Double

    enum CodingKeys: String, CodingKey {
        case id, name, address, latitude, longitude
        case chainID = "chain_id"
        case chainName = "chain_name"
        case chainDefault = "chain_default"
        case dietCokeCount = "diet_coke_count"
        case dietPepsiCount = "diet_pepsi_count"
        case otherDietCount = "other_diet_count"
        case noDietCount = "no_diet_count"
        case imposterCount = "imposter_count"
        case reportCount = "report_count"
        case lastReportAt = "last_report_at"
        case myPour = "my_pour"
        case distanceM = "distance_m"
    }

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }

    func count(for pour: DietPour) -> Int {
        switch pour {
        case .dietCoke: return dietCokeCount
        case .dietPepsi: return dietPepsiCount
        case .otherDiet: return otherDietCount
        case .noDiet: return noDietCount
        }
    }
}

extension GuidePlace: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// The headline for a place.
enum PlaceVerdict: Equatable {
    /// Pours real Diet Coke.
    case ally
    /// Calls it Diet Coke, pours something else.
    case imposter
    case pepsi
    case otherCola
    case noDiet
    /// Reports disagree.
    case mixed
    /// The chain is switching suppliers right now; locations vary.
    case switching
    /// Nobody has reported it and it isn't a known chain.
    case unknown

    var title: String {
        switch self {
        case .ally: return "Ally"
        case .imposter: return "Imposter"
        case .pepsi: return "Pepsi place"
        case .otherCola: return "Off-brand cola"
        case .noDiet: return "No diet cola"
        case .mixed: return "Mixed reports"
        case .switching: return "Switching"
        case .unknown: return "Not reported yet"
        }
    }

    var icon: String {
        switch self {
        case .ally: return "checkmark.seal.fill"
        case .imposter: return "theatermasks.fill"
        case .pepsi: return "xmark.seal.fill"
        case .otherCola: return "questionmark.circle.fill"
        case .noDiet: return "nosign"
        case .mixed: return "arrow.left.arrow.right"
        case .switching: return "arrow.triangle.2.circlepath"
        case .unknown: return "questionmark"
        }
    }

    var color: Color {
        switch self {
        case .ally: return .green
        case .imposter: return .purple
        case .pepsi: return .blue
        case .otherCola, .mixed: return .orange
        case .switching: return .teal
        case .noDiet: return .gray
        case .unknown: return .secondary
        }
    }

    /// Map pins can't use `.secondary`.
    var tint: Color { self == .unknown ? .gray : color }

    static func from(pour: DietPour) -> PlaceVerdict {
        switch pour {
        case .dietCoke: return .ally
        case .dietPepsi: return .pepsi
        case .otherDiet: return .otherCola
        case .noDiet: return .noDiet
        }
    }

    /// Reports win over the chain's usual pour, unless they all predate a switch
    /// the chain has since started. Half or more saying "called it Diet Coke,
    /// poured something else" makes an imposter; otherwise a clear majority decides.
    static func from(place: GuidePlace?, chain: GuideChain?, now: Date = .now) -> (verdict: PlaceVerdict, fromChain: Bool) {
        if let place, place.reportCount > 0 {
            let predatesSwitch: Bool = {
                guard let start = chain?.switchStartDate, now >= start, let last = place.lastReportAt else { return false }
                return last < start
            }()
            if !predatesSwitch {
                if place.imposterCount * 2 >= place.reportCount { return (.imposter, false) }
                let ranked = DietPour.allCases.map { ($0, place.count(for: $0)) }.sorted { $0.1 > $1.1 }
                if ranked[0].1 * 2 > place.reportCount { return (from(pour: ranked[0].0), false) }
                return (.mixed, false)
            }
        }
        if let chain {
            switch chain.status(on: now) {
            case .pour(let pour): return (from(pour: pour), true)
            case .switching: return (.switching, true)
            }
        }
        if let pour = place?.chainDefault { return (from(pour: pour), true) }
        return (.unknown, false)
    }
}

/// Something you can look at in the guide: an Apple Maps result, a reported
/// place, or both once they're matched up.
struct GuideCandidate: Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let address: String?
    let coordinate: CLLocationCoordinate2D
    let applePlaceID: String?
    var place: GuidePlace?
    var chain: GuideChain?

    static func == (a: GuideCandidate, b: GuideCandidate) -> Bool {
        a.id == b.id && a.place == b.place && a.chain?.id == b.chain?.id
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var verdict: (verdict: PlaceVerdict, fromChain: Bool) { PlaceVerdict.from(place: place, chain: chain) }

    func distance(from c: CLLocationCoordinate2D) -> CLLocationDistance {
        RestaurantGuideService.distance(coordinate, c)
    }

    init(place: GuidePlace) {
        id = place.id.uuidString
        name = place.name
        address = place.address
        coordinate = place.coordinate
        applePlaceID = nil
        self.place = place
    }

    init(mapItem: MKMapItem) {
        let placemark = mapItem.placemark
        applePlaceID = mapItem.identifier?.rawValue
        id = applePlaceID ?? "\(placemark.coordinate.latitude),\(placemark.coordinate.longitude),\(mapItem.name ?? "")"
        name = mapItem.name ?? "Unnamed place"
        address = [placemark.subThoroughfare, placemark.thoroughfare, placemark.locality]
            .compactMap { $0 }.joined(separator: " ").nilIfEmpty
        coordinate = placemark.coordinate
    }

    /// Opens Apple Maps with directions here.
    func openDirections() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Service

@MainActor
final class RestaurantGuideService: ObservableObject {
    static let shared = RestaurantGuideService()

    @Published private(set) var chains: [GuideChain] = []
    /// Reported places around the last loaded point.
    @Published private(set) var nearby: [GuidePlace] = []
    /// Apple Maps restaurants around the last loaded point, reported or not.
    @Published private(set) var restaurants: [GuideCandidate] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private var supabase: SupabaseService { .shared }
    private var lastNearbyCenter: CLLocationCoordinate2D?
    private var lastRestaurantsCenter: CLLocationCoordinate2D?

    /// Places that could pour a fountain drink.
    static let poiFilter = MKPointOfInterestFilter(including: [
        .restaurant, .cafe, .bakery, .brewery, .winery, .nightlife, .movieTheater, .stadium, .foodMarket, .gasStation,
    ])

    func loadChains() async {
        guard chains.isEmpty, await supabase.ensureSession() != nil else { return }
        do {
            chains = try await supabase.client.from("chains").select().execute().value
        } catch {
            AppLogger.supabase.error("Guide chains failed: \(error.localizedDescription)")
        }
    }

    func chain(for name: String) -> GuideChain? {
        chains.filter { $0.matches(name) }.max { $0.name.count < $1.name.count }
    }

    func chain(id: String?) -> GuideChain? {
        guard let id else { return nil }
        return chains.first { $0.id == id }
    }

    /// Reports and restaurants around a point, together.
    func loadAround(_ center: CLLocationCoordinate2D, force: Bool = false) async {
        async let reports: Void = loadNearby(around: center, force: force)
        async let places: Void = loadRestaurants(around: center, force: force)
        _ = await (reports, places)
    }

    /// Reported places around a point (8 km by default).
    func loadNearby(around center: CLLocationCoordinate2D, radiusM: Double = 8000, force: Bool = false) async {
        if !force, let last = lastNearbyCenter, Self.distance(last, center) < 500 { return }
        guard await supabase.ensureSession() != nil else {
            errorMessage = "Couldn't reach the guide. Check your connection."
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            nearby = try await supabase.client
                .rpc("nearby_places", params: NearbyParams(p_latitude: center.latitude, p_longitude: center.longitude, p_radius_m: radiusM))
                .execute().value
            lastNearbyCenter = center
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load nearby reports."
            AppLogger.supabase.error("Guide nearby failed: \(error.localizedDescription)")
        }
    }

    /// Restaurants Apple Maps knows about around a point, no search needed.
    func loadRestaurants(around center: CLLocationCoordinate2D, radiusM: Double = 1500, force: Bool = false) async {
        if !force, let last = lastRestaurantsCenter, Self.distance(last, center) < 300 { return }
        let request = MKLocalPointsOfInterestRequest(center: center, radius: radiusM)
        request.pointOfInterestFilter = Self.poiFilter
        do {
            let response = try await MKLocalSearch(request: request).start()
            restaurants = response.mapItems.map(GuideCandidate.init(mapItem:))
            lastRestaurantsCenter = center
        } catch {
            AppLogger.supabase.error("Guide restaurants failed: \(error.localizedDescription)")
        }
    }

    /// Everything around a point, closest first: Apple Maps restaurants matched to
    /// their reports and chain, plus reported places Apple Maps didn't return.
    func candidates(near center: CLLocationCoordinate2D, limit: Int = 60) -> [GuideCandidate] {
        let resolved = restaurants.map(resolve)
        let matched = Set(resolved.compactMap { $0.place?.id })
        let reportedOnly = nearby.filter { !matched.contains($0.id) }.map { resolve(GuideCandidate(place: $0)) }
        return Array((resolved + reportedOnly)
            .sorted { $0.distance(from: center) < $1.distance(from: center) }
            .prefix(limit))
    }

    /// The restaurant you're probably standing in, if one is close enough.
    func here(at center: CLLocationCoordinate2D) -> GuideCandidate? {
        guard let first = candidates(near: center, limit: 1).first, first.distance(from: center) <= 60 else { return nil }
        return first
    }

    /// Pairs a map result with a reported place within 120 m that shares its name,
    /// refreshes a reported place's counts, and finds the chain.
    func resolve(_ candidate: GuideCandidate) -> GuideCandidate {
        var c = candidate
        if let id = c.place?.id {
            if let fresh = nearby.first(where: { $0.id == id }) { c.place = fresh }
        } else {
            let key = GuideChain.squash(c.name)
            c.place = nearby
                .filter {
                    Self.distance($0.coordinate, c.coordinate) < 120
                        && (GuideChain.squash($0.name).hasPrefix(key) || key.hasPrefix(GuideChain.squash($0.name)))
                }
                .min { $0.distanceM < $1.distanceM }
        }
        if c.chain == nil { c.chain = chain(id: c.place?.chainID) ?? chain(for: c.name) }
        return c
    }

    /// Saves (or changes) your report and refreshes the counts.
    @discardableResult
    func submitReport(for candidate: GuideCandidate, pour: DietPour, claimedDietCoke: Bool = false,
                      note: String? = nil, source: String = "guide") async throws -> UUID {
        guard await supabase.ensureSession() != nil else { throw GuideError.offline }
        let placeID: UUID = try await supabase.client
            .rpc("submit_place_report", params: SubmitParams(
                p_name: candidate.name,
                p_latitude: candidate.coordinate.latitude,
                p_longitude: candidate.coordinate.longitude,
                p_pour: pour.rawValue,
                p_claimed_diet_coke: pour != .dietCoke && claimedDietCoke,
                p_address: candidate.address,
                p_apple_place_id: candidate.applePlaceID,
                p_google_place_id: nil,
                p_note: note?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ))
            .execute().value
        TelemetryService.restaurantReported(pour: pour.rawValue, source: source)
        await loadNearby(around: candidate.coordinate, force: true)
        return placeID
    }

    /// Takes back your report (the "Undo" after a one-tap verify).
    func deleteMyReport(placeID: UUID, near coordinate: CLLocationCoordinate2D) async throws {
        guard await supabase.ensureSession() != nil else { throw GuideError.offline }
        // Row-level security limits deletes to your own report.
        try await supabase.client.from("place_reports").delete().eq("place_id", value: placeID.uuidString).execute()
        await loadNearby(around: coordinate, force: true)
    }

    func myReports() async throws -> [MyPlaceReport] {
        guard await supabase.ensureSession() != nil else { throw GuideError.offline }
        return try await supabase.client.rpc("my_place_reports").execute().value
    }

    nonisolated static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    enum GuideError: LocalizedError {
        case offline
        var errorDescription: String? { "Couldn't reach the guide. Check your connection." }
    }
}

struct MyPlaceReport: Decodable, Identifiable {
    let placeID: UUID
    let name: String
    let address: String?
    let latitude: Double
    let longitude: Double
    let pour: DietPour
    let claimedDietCoke: Bool
    let note: String?
    let updatedAt: Date

    var id: UUID { placeID }

    enum CodingKeys: String, CodingKey {
        case name, address, latitude, longitude, pour, note
        case placeID = "place_id"
        case claimedDietCoke = "claimed_diet_coke"
        case updatedAt = "updated_at"
    }
}

private struct NearbyParams: Encodable {
    let p_latitude: Double
    let p_longitude: Double
    let p_radius_m: Double
}

private struct SubmitParams: Encodable {
    let p_name: String
    let p_latitude: Double
    let p_longitude: Double
    let p_pour: String
    let p_claimed_diet_coke: Bool
    let p_address: String?
    let p_apple_place_id: String?
    let p_google_place_id: String?
    let p_note: String?
}

// MARK: - Location

/// When-in-use location for "near me". The guide works without it (search only).
@MainActor
final class GuideLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var coordinate: CLLocationCoordinate2D?
    @Published private(set) var status: CLAuthorizationStatus

    private let manager = CLLocationManager()

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        coordinate = Self.fakeCoordinate
    }

    var isDenied: Bool { Self.fakeCoordinate == nil && (status == .denied || status == .restricted) }
    var isAuthorized: Bool { Self.fakeCoordinate != nil || status == .authorizedWhenInUse || status == .authorizedAlways }

    /// Debug builds: Settings → Debug → Fake guide location, or
    /// `-debugGuideLocation "40.7580,-73.9855"` at launch. Pretends you're there.
    static var fakeCoordinate: CLLocationCoordinate2D? {
        #if DEBUG
        guard let raw = UserDefaults.standard.string(forKey: "debugGuideLocation") else { return nil }
        let parts = raw.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 2 else { return nil }
        return CLLocationCoordinate2D(latitude: parts[0], longitude: parts[1])
        #else
        return nil
        #endif
    }

    /// Asks for permission the first time; afterwards just refreshes the location.
    func request() {
        if let fake = Self.fakeCoordinate { coordinate = fake; return }
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if isAuthorized {
            manager.requestLocation()
        }
    }

    /// Refreshes only if already allowed: never shows the permission prompt.
    func refreshIfAuthorized() {
        if let fake = Self.fakeCoordinate { coordinate = fake; return }
        if isAuthorized { manager.requestLocation() }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.status = status
            if Self.fakeCoordinate == nil, self.isAuthorized { self.manager.requestLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in self.coordinate = Self.fakeCoordinate ?? c }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        AppLogger.supabase.error("Guide location failed: \(error.localizedDescription)")
    }
}
