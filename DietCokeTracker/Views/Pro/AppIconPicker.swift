import SwiftUI
import UIKit

/// Alternate home screen icons. The names match the `AppIcon-*` sets listed in
/// the ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES build setting.
enum AppIconOption: String, CaseIterable, Identifiable {
    case classic = "Classic"
    case silver = "Silver"
    case midnight = "Midnight"
    case neon = "Neon"
    case forest = "Forest"
    case sunset = "Sunset"

    var id: String { rawValue }

    /// nil is the primary icon.
    var iconName: String? { self == .classic ? nil : "AppIcon-\(rawValue)" }

    var previewImage: String { "IconPreview-\(rawValue)" }

    var isPro: Bool { self != .classic }

    static var current: AppIconOption {
        let name = UIApplication.shared.alternateIconName
        return allCases.first { $0.iconName == name } ?? .classic
    }
}

struct AppIconPickerView: View {
    @EnvironmentObject private var purchaseService: PurchaseService
    @State private var selected = AppIconOption.current
    @State private var showingPaywall = false
    @State private var errorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 16)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(AppIconOption.allCases) { option in
                    Button {
                        choose(option)
                    } label: {
                        VStack(spacing: 8) {
                            Image(option.previewImage)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 80, height: 80)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(selected == option ? Color.dietCokeRed : .clear, lineWidth: 3)
                                        .padding(-4)
                                )
                                .overlay(alignment: .topTrailing) {
                                    if option.isPro && !purchaseService.isPremium {
                                        ProTag().offset(x: 6, y: -6)
                                    }
                                }
                            Text(option.rawValue)
                                .font(.subheadline.weight(selected == option ? .semibold : .regular))
                                .foregroundStyle(.primary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(option.rawValue) icon\(option.isPro && !purchaseService.isPremium ? ", Pro" : "")")
                    .accessibilityAddTraits(selected == option ? .isSelected : [])
                }
            }
            .padding()

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
            }
        }
        .navigationTitle("App Icon")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPaywall) {
            PaywallView(highlight: .appIcons)
        }
    }

    private func choose(_ option: AppIconOption) {
        guard option != selected else { return }
        if option.isPro && !purchaseService.isPremium {
            showingPaywall = true
            return
        }
        guard UIApplication.shared.supportsAlternateIcons else {
            errorMessage = "This device doesn't support changing the app icon."
            return
        }
        UIApplication.shared.setAlternateIconName(option.iconName) { error in
            Task { @MainActor in
                if let error {
                    errorMessage = "Couldn't change the icon: \(error.localizedDescription)"
                } else {
                    selected = option
                    errorMessage = nil
                }
            }
        }
    }
}
