import SwiftUI

struct BrandSelectorView: View {
    @Binding var selectedBrand: BeverageBrand?
    let defaultBrand: BeverageBrand
    @State private var confirmingStray = false

    private var effectiveBrand: BeverageBrand {
        selectedBrand ?? defaultBrand
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Beverage")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundColor(.dietCokeCharcoal)

            HStack(spacing: 8) {
                ForEach(BeverageBrand.loyal) { brand in
                    BrandButton(
                        brand: brand,
                        isSelected: effectiveBrand == brand,
                        isDefault: defaultBrand == brand && selectedBrand == nil
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedBrand = brand
                        }
                    }
                }
            }

            strayRow
        }
        .padding(12)
        .background(Color.dietCokeCardBackground)
        .cornerRadius(12)
        // An alert, not a confirmationDialog: that one shows as a popover and drops the cancel button.
        .alert("Regular Coke? Really?", isPresented: $confirmingStray) {
            Button("Yes, I strayed") {
                withAnimation(.easeInOut(duration: 0.2)) { selectedBrand = .regularCoke }
                HapticManager.lightImpact()
            }
            Button("Never mind, I'm loyal", role: .cancel) {}
        } message: {
            Text("We'll log it, but it won't count toward your streak, stats, badges or the leaderboard.")
        }
    }

    /// Regular Coke is easy to find, but never one of the real choices above.
    @ViewBuilder
    private var strayRow: some View {
        if effectiveBrand.isRegularCoke {
            HStack(spacing: 8) {
                BrandIconView(brand: .regularCoke, size: DrinkIconSize.sm)
                    .foregroundStyle(BeverageBrand.regularCoke.color)
                Text(RegularCokeShame.pickerLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button("Undo") {
                    withAnimation(.easeInOut(duration: 0.2)) { selectedBrand = nil }
                }
                .font(.caption.weight(.semibold))
            }
            .padding(10)
            .background(BeverageBrand.regularCoke.lightColor, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .combine)
        } else {
            Button {
                confirmingStray = true
            } label: {
                HStack(spacing: 8) {
                    BrandIconView(brand: .regularCoke, size: DrinkIconSize.sm)
                    (Text(BeverageBrand.regularCoke.rawValue).fontWeight(.semibold)
                        + Text(" · ")
                        + Text(RegularCokeShame.pickerTeaser).italic())
                        .font(.caption)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.secondary)
                .padding(10)
                .background(BeverageBrand.regularCoke.lightColor, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Regular Coke, \(RegularCokeShame.pickerTeaser)")
        }
    }
}

struct BrandButton: View {
    let brand: BeverageBrand
    let isSelected: Bool
    let isDefault: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(isSelected ? AnyShapeStyle(brand.gradient) : AnyShapeStyle(brand.lightColor))
                        .frame(width: 42, height: 42)

                    BrandIconView(brand: brand, size: DrinkIconSize.sm)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(brand.iconGradient))
                }

                Text(brand.shortName)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(isSelected ? AnyShapeStyle(brand.iconGradient) : AnyShapeStyle(.secondary))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(isSelected ? brand.lightColor : Color.clear)
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? brand.color : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(brand.rawValue)\(isDefault ? ", default" : "")")
        .accessibilityHint(isSelected ? "Currently selected" : "Double tap to select")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
private struct BrandSelectorPreviewWrapper: View {
    @State private var brand: BeverageBrand? = nil
    var body: some View {
        BrandSelectorView(selectedBrand: $brand, defaultBrand: .dietCoke)
            .padding()
    }
}

#Preview("Selector") {
    BrandSelectorPreviewWrapper()
        .withPreviewEnvironment()
}

#Preview("Single button — selected") {
    BrandButton(brand: .dietCoke, isSelected: true, isDefault: true) {}
        .padding()
}
#endif
