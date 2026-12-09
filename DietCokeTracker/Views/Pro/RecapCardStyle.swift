import SwiftUI

/// Looks for the Wrapped and monthly recap share cards. Midnight is free;
/// the rest come with Pro.
enum RecapCardStyle: String, CaseIterable, Identifiable {
    case midnight, red, silver, ice, ember, plum, gold

    var id: String { rawValue }

    var isPro: Bool { self != .midnight }

    var title: String { rawValue.capitalized }

    var palette: WrappedPalette {
        switch self {
        case .midnight: return .midnight
        case .red: return .red
        case .silver: return .silver
        case .ice: return .ice
        case .ember: return .ember
        case .plum: return .plum
        case .gold: return .gold
        }
    }

    /// The glow and sipper-type circle. White on red would vanish, so red gets dark.
    var accent: Color {
        switch self {
        case .midnight: return Color(red: 0.98, green: 0.22, blue: 0.27)
        case .red: return Color(red: 0.35, green: 0.0, blue: 0.04)
        default: return palette.accent
        }
    }
}

/// Row of style swatches. Locked styles open the paywall for free users.
struct RecapStylePicker: View {
    @Binding var style: RecapCardStyle
    let isPremium: Bool
    let onLocked: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(RecapCardStyle.allCases) { option in
                    Button {
                        if option.isPro && !isPremium {
                            onLocked()
                        } else {
                            style = option
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(option.palette.background)
                                .frame(width: 38, height: 38)
                                .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 1))
                            if style == option {
                                Circle().stroke(Color.white, lineWidth: 3).frame(width: 46, height: 46)
                            }
                            if option.isPro && !isPremium {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(option.palette.foreground)
                            }
                        }
                        .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(option.title) style\(option.isPro && !isPremium ? ", Pro" : "")")
                    .accessibilityAddTraits(style == option ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4)
        }
    }
}
