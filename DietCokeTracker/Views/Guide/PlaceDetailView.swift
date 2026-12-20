import SwiftUI
import MapKit

/// One restaurant: what it pours, how sure we are, and one tap to verify.
struct PlaceDetailView: View {
    let candidate: GuideCandidate
    @StateObject private var guide = RestaurantGuideService.shared

    var body: some View {
        // Re-resolve so counts update right after you verify.
        let c = guide.resolve(candidate)
        let (verdict, fromChain) = c.verdict
        let summary = GuideSummary(c)
        List {
            Section {
                VStack(spacing: 10) {
                    VerdictIcon(verdict: verdict, size: 64, unverified: fromChain)
                    Text(summary.headline)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(verdict == .unknown ? .primary : verdict.color)
                        .multilineTextAlignment(.center)
                    if let detail = summary.detail {
                        Text(detail).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    }
                    Text(explanation(c, verdict: verdict, fromChain: fromChain))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }

            Section {
                VerifyButtons(candidate: c)
                if let mine = c.place?.myPour {
                    Text("Your report: \(mine.title)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(c.place?.myPour == nil ? "Been here? Ordered a Diet Coke?" : "Your report")
            }

            if let place = c.place, place.reportCount > 0 {
                Section("What people got") {
                    PourBreakdown(place: place)
                    if place.imposterCount > 0 {
                        Label("\(place.imposterCount) said it was sold as Diet Coke", systemImage: "theatermasks.fill")
                            .font(.subheadline)
                            .foregroundStyle(.purple)
                    }
                }
            }

            Section {
                Map(initialPosition: .region(MKCoordinateRegion(center: c.coordinate, latitudinalMeters: 600, longitudinalMeters: 600))) {
                    Marker(c.name, systemImage: verdict.icon, coordinate: c.coordinate)
                        .tint(verdict.tint)
                }
                .frame(height: 170)
                .listRowInsets(EdgeInsets())
                .allowsHitTesting(false)
                if let address = c.address {
                    Text(address).font(.subheadline).foregroundStyle(.secondary)
                }
                Button {
                    c.openDirections()
                } label: {
                    Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                }
            } footer: {
                if fromChain, let chain = c.chain {
                    chainFooter(chain)
                }
            }
        }
        .navigationTitle(c.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func chainFooter(_ chain: GuideChain) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let note = chain.note { Text(note) }
            if let source = chain.sourceURL, let url = URL(string: source) {
                let checked = GuideChain.day(chain.checkedOn).map { " · checked \($0.formatted(.dateTime.month(.abbreviated).year()))" } ?? ""
                Link("Chain info: \(url.host() ?? "source")\(checked)", destination: url)
            }
        }
        .font(.caption)
    }

    private func explanation(_ c: GuideCandidate, verdict: PlaceVerdict, fromChain: Bool) -> String {
        if fromChain, let chain = c.chain {
            switch chain.status() {
            case .switching(let from, let to):
                return "\(chain.name) is switching from \(from.shortTitle) to \(to.shortTitle), and locations change over at different times. Tell everyone which this one pours."
            case .pour(let pour):
                return "\(chain.name) restaurants usually pour \(pour == .dietCoke ? "real Diet Coke" : pour.shortTitle), but nobody has verified this location yet."
            }
        }
        switch verdict {
        case .ally: return "People who ordered a Diet Coke here got the real thing."
        case .imposter: return "Sold as Diet Coke, but people got something else."
        case .pepsi: return "This place pours Diet Pepsi."
        case .otherCola: return "This place pours a different diet cola."
        case .noDiet: return "No diet cola here, according to reports."
        case .mixed: return "Reports disagree. It might depend on the day or the machine."
        case .switching: return "This chain is switching suppliers. Locations vary."
        case .unknown: return "Nobody has reported this place yet. Been here? Tell everyone what they pour."
        }
    }
}

/// One coloured bar for the reports, with counts under it.
private struct PourBreakdown: View {
    let place: GuidePlace

    var body: some View {
        let pours = DietPour.allCases.filter { place.count(for: $0) > 0 }
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(pours) { pour in
                        Rectangle()
                            .fill(PlaceVerdict.from(pour: pour).tint)
                            .frame(width: max(4, geo.size.width * CGFloat(place.count(for: pour)) / CGFloat(max(place.reportCount, 1)) - 2))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())
            HStack(spacing: 12) {
                ForEach(pours) { pour in
                    Label("\(place.count(for: pour)) \(pour.shortTitle)", systemImage: pour.icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PlaceVerdict.from(pour: pour).tint)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - "Something else" sheet

/// What they poured instead, and whether they passed it off as Diet Coke.
struct SomethingElseSheet: View {
    let candidate: GuideCandidate
    var source = "guide"
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @StateObject private var guide = RestaurantGuideService.shared
    @State private var pour: DietPour?
    @State private var calledItDietCoke: Bool?
    @State private var showingNote = false
    @State private var note = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var detent: PresentationDetent = .medium

    private let options: [DietPour] = [.dietPepsi, .otherDiet, .noDiet]

    private var needsImposterAnswer: Bool { pour == .dietPepsi || pour == .otherDiet }
    private var canSave: Bool { pour != nil && (!needsImposterAnswer || calledItDietCoke != nil) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("You ordered a Diet Coke. What did you get?")
                        .font(.headline)
                    VStack(spacing: 8) {
                        ForEach(options) { option in
                            choice(option)
                        }
                    }

                    if needsImposterAnswer {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Did the menu or staff call it Diet Coke?")
                                .font(.headline)
                            HStack(spacing: 8) {
                                yesNo(true, "Yes, they did")
                                yesNo(false, "No")
                            }
                            Text("\"Yes\" flags it as an imposter so nobody else gets caught out.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if showingNote {
                        TextField("e.g. Diet Coke in cans only, fountain is Pepsi", text: $note, axis: .vertical)
                            .lineLimit(2...4)
                            .padding(12)
                            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                            .onChange(of: note) { _, v in if v.count > 280 { note = String(v.prefix(280)) } }
                    } else {
                        Button {
                            showingNote = true
                        } label: {
                            Label("Add a note", systemImage: "plus.bubble")
                                .font(.subheadline.weight(.semibold))
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red).font(.footnote)
                    }
                }
                .padding()
                .animation(.easeInOut(duration: 0.2), value: pour)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    Task { await save() }
                } label: {
                    Group {
                        if isSaving { ProgressView().tint(.white) } else { Text("Save Report") }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(canSave ? Color.dietCokeRed : Color.gray.opacity(0.4), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(.white)
                }
                .disabled(!canSave || isSaving)
                .padding(.horizontal)
                .padding(.vertical, 12)
                // Solid, so the choices never show through behind the button.
                .background(Color(.systemBackground).ignoresSafeArea())
                .overlay(alignment: .top) { Divider() }
            }
            .navigationTitle(candidate.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear {
                if let mine = candidate.place?.myPour, mine != .dietCoke { pour = mine }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .onChange(of: pour) { _, _ in
            // The follow-up question needs the room.
            withAnimation { detent = .large }
        }
    }

    private func choice(_ option: DietPour) -> some View {
        let selected = pour == option
        let tint = PlaceVerdict.from(pour: option).tint
        return Button {
            pour = option
            if !(option == .dietPepsi || option == .otherDiet) { calledItDietCoke = nil }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: option.icon).foregroundStyle(tint).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    Text(option.detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? tint : Color.secondary.opacity(0.4))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? tint.opacity(0.12) : Color.secondary.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }

    private func yesNo(_ value: Bool, _ title: String) -> some View {
        let selected = calledItDietCoke == value
        return Button {
            calledItDietCoke = value
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? (value ? Color.purple : Color.secondary).opacity(0.2) : Color.secondary.opacity(0.08)))
                .foregroundStyle(selected && value ? .purple : .primary)
        }
        .buttonStyle(.plain)
    }

    private func save() async {
        guard let pour else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await guide.submitReport(for: candidate, pour: pour, claimedDietCoke: calledItDietCoke == true,
                                         note: showingNote ? note : nil, source: source)
            HapticManager.success()
            onSaved()
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "Couldn't save your report. Try again in a moment."
            AppLogger.supabase.error("Guide report failed: \(error.localizedDescription)")
        }
    }
}
