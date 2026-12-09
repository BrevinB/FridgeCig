import SwiftUI

/// Shows Pro content to subscribers. Everyone else sees a blurred preview of
/// the real thing with an unlock button, so they know what they'd get.
struct ProGate<Content: View>: View {
    let feature: ProFeature
    @ViewBuilder let content: () -> Content
    @EnvironmentObject private var purchaseService: PurchaseService
    @State private var showingPaywall = false

    var body: some View {
        if purchaseService.isPremium {
            content()
        } else {
            content()
                .blur(radius: 7)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    Button {
                        showingPaywall = true
                        TelemetryService.proGateTapped(feature.rawValue)
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "lock.fill")
                                .font(.title3.weight(.bold))
                            Text(feature.title)
                                .font(.headline)
                            Text("Unlock with Pro")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Color.dietCokeRed))
                                .foregroundStyle(.white)
                        }
                        .padding(18)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                }
                .sheet(isPresented: $showingPaywall) {
                    PaywallView(highlight: feature)
                }
        }
    }
}

/// A small "PRO" tag for rows that lead to Pro features.
struct ProTag: View {
    var body: some View {
        Text("PRO")
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.orange))
            .foregroundStyle(.white)
            .accessibilityLabel("Pro feature")
    }
}

/// Card chrome shared by the Stats sections.
struct ProSectionCard<Content: View>: View {
    let title: String
    let icon: String
    var tint: Color = .dietCokeRed
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                Text(title).font(.headline)
            } icon: {
                Image(systemName: icon).foregroundStyle(tint)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(colorScheme == .dark ? Color(white: 0.12) : .white)
        )
    }
}
