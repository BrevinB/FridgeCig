import SwiftUI
import MapKit

// MARK: - Wording

/// The two lines a place gets everywhere: what it pours, and how sure we are.
struct GuideSummary {
    let headline: String
    let detail: String?

    init(_ candidate: GuideCandidate, now: Date = .now) {
        let (verdict, fromChain) = candidate.verdict
        if fromChain, let chain = candidate.chain {
            switch chain.status(on: now) {
            case .pour(let pour):
                headline = "Usually \(pour.shortTitle)"
                detail = chain.isLowConfidence ? "Not verified here · chain info unconfirmed" : "Not verified here yet"
            case .switching(_, let to):
                headline = "Switching to \(to.shortTitle)"
                detail = "Locations vary right now · verify this one"
            }
            return
        }
        guard let place = candidate.place, place.reportCount > 0 else {
            headline = "Not reported yet"
            detail = nil
            return
        }
        switch verdict {
        case .ally: headline = "Real Diet Coke"
        case .imposter: headline = "Calls it Diet Coke, but it isn't"
        case .pepsi: headline = "Diet Pepsi"
        case .otherCola: headline = "Another diet cola"
        case .noDiet: headline = "No diet cola"
        case .mixed: headline = "Mixed reports"
        case .switching, .unknown: headline = verdict.title
        }
        let count = verdict == .ally ? place.dietCokeCount : place.reportCount
        var parts = [verdict == .ally
            ? "Verified by \(count) \(count == 1 ? "person" : "people")"
            : "\(count) report\(count == 1 ? "" : "s")"]
        if let last = place.lastReportAt {
            parts.append(last.formatted(.relative(presentation: .named)))
        }
        detail = parts.joined(separator: " · ")
    }
}

// MARK: - Pieces

struct VerdictIcon: View {
    let verdict: PlaceVerdict
    var size: CGFloat = 36
    /// Chain defaults get a dashed ring: a guess until someone verifies.
    var unverified = false

    var body: some View {
        Image(systemName: verdict.icon)
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(verdict.tint.opacity(unverified ? 0.55 : 1)))
            .overlay {
                if unverified {
                    Circle().strokeBorder(verdict.tint, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                        .padding(-3)
                }
            }
            .accessibilityLabel(unverified ? "\(verdict.title), not verified" : verdict.title)
    }
}

/// One place in a list.
struct GuideRow: View {
    let candidate: GuideCandidate
    var from: CLLocationCoordinate2D?

    var body: some View {
        let (verdict, fromChain) = candidate.verdict
        let summary = GuideSummary(candidate)
        HStack(spacing: 12) {
            VerdictIcon(verdict: verdict, unverified: fromChain)
            VStack(alignment: .leading, spacing: 2) {
                Text(candidate.name).font(.body.weight(.semibold)).lineLimit(1)
                Text(summary.headline)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(verdict == .unknown ? .secondary : verdict.color)
                    .lineLimit(1)
                if let detail = summary.detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let from {
                Text(Self.distance(candidate.distance(from: from)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    static func distance(_ meters: Double) -> String {
        // "350 ft" / "1.2 mi" (or "120 m" / "1.4 km"): whole numbers up close.
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road,
                                    numberFormatStyle: .number.precision(.fractionLength(meters < 1000 ? 0...0 : 0...1))))
    }
}

/// "Real Diet Coke" / "Something else": one tap to verify, with an Undo.
struct VerifyButtons: View {
    let candidate: GuideCandidate
    var source = "guide"

    @StateObject private var guide = RestaurantGuideService.shared
    @State private var isSaving = false
    @State private var saved: Saved?
    @State private var showingOther = false
    @State private var errorMessage: String?

    private struct Saved {
        let placeID: UUID
        let previous: DietPour?
        let message: String
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let saved {
                HStack {
                    Label(saved.message, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                    Spacer()
                    Button("Undo") { Task { await undo(saved) } }
                        .font(.subheadline.weight(.semibold))
                        .disabled(isSaving)
                }
                .transition(.opacity)
            } else {
                // Side by side when they fit, stacked on narrower phones.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { dietCokeButton; somethingElseButton }
                    VStack(spacing: 8) { dietCokeButton; somethingElseButton }
                }
                .buttonStyle(.plain)
                .disabled(isSaving)
                .overlay { if isSaving { ProgressView() } }
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: saved != nil)
        .sheet(isPresented: $showingOther) {
            SomethingElseSheet(candidate: candidate, source: source) {
                saved = nil
                errorMessage = nil
            }
        }
    }

    private var dietCokeButton: some View {
        Button {
            Task { await verifyDietCoke() }
        } label: {
            pill(candidate.place?.myPour == .dietCoke ? "Still Diet Coke" : "Real Diet Coke",
                 icon: "checkmark.seal.fill", fill: .green, text: .white)
        }
    }

    private var somethingElseButton: some View {
        Button {
            showingOther = true
        } label: {
            pill("Something else", icon: "xmark.seal", fill: Color.secondary.opacity(0.15), text: .primary)
        }
    }

    private func pill(_ title: String, icon: String, fill: Color, text: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title).lineLimit(1)
        }
            .font(.subheadline.weight(.bold))
            .fixedSize()
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundStyle(text)
    }

    private func verifyDietCoke() async {
        let previous = candidate.place?.myPour
        isSaving = true
        defer { isSaving = false }
        do {
            let id = try await guide.submitReport(for: candidate, pour: .dietCoke, source: source)
            HapticManager.success()
            errorMessage = nil
            saved = Saved(placeID: id, previous: previous, message: "Thanks! Marked real Diet Coke")
        } catch {
            errorMessage = "Couldn't save. Check your connection and try again."
            AppLogger.supabase.error("Guide verify failed: \(error.localizedDescription)")
        }
    }

    private func undo(_ saved: Saved) async {
        isSaving = true
        defer { isSaving = false }
        do {
            if let previous = saved.previous {
                try await guide.submitReport(for: candidate, pour: previous, source: "undo")
            } else {
                try await guide.deleteMyReport(placeID: saved.placeID, near: candidate.coordinate)
            }
            self.saved = nil
        } catch {
            errorMessage = "Couldn't undo. Try again in a moment."
        }
    }
}

/// The restaurant you're standing in, with the verify buttons right there.
struct HereCard: View {
    let candidate: GuideCandidate

    var body: some View {
        let (verdict, fromChain) = candidate.verdict
        let summary = GuideSummary(candidate)
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink {
                PlaceDetailView(candidate: candidate)
            } label: {
                HStack(spacing: 12) {
                    VerdictIcon(verdict: verdict, size: 44, unverified: fromChain)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("You're at").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(candidate.name).font(.headline).lineLimit(1)
                        Text(summary.headline)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(verdict == .unknown ? .secondary : verdict.color)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            Text(candidate.place?.myPour == nil ? "What do they pour when you order a Diet Coke?" : "Still the same? Verifying again keeps it fresh.")
                .font(.caption)
                .foregroundStyle(.secondary)
            VerifyButtons(candidate: candidate, source: "here")
        }
        .padding(.vertical, 6)
    }
}

/// The verdict colours, small.
struct GuideLegend: View {
    var body: some View {
        HStack(spacing: 12) {
            item(.ally, "Real Diet Coke")
            item(.pepsi, "Pepsi")
            item(.imposter, "Imposter")
        }
        .font(.caption2.weight(.semibold))
    }

    private func item(_ verdict: PlaceVerdict, _ text: String) -> some View {
        Label(text, systemImage: verdict.icon).foregroundStyle(verdict.color)
    }
}
