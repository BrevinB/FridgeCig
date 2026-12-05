import SwiftUI

struct UnitsSection: View {
    @EnvironmentObject var preferences: UserPreferences

    var body: some View {
        Section {
            Picker(selection: $preferences.volumeUnit) {
                ForEach(VolumeUnit.allCases) { unit in
                    Text(unit.title).tag(unit)
                }
            } label: {
                Label("Volume", systemImage: "drop.fill")
            }
        } header: {
            Text("Units")
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        let example = "A regular can shows as \(Volume.drink(DrinkType.regularCan.ounces))."
        if preferences.volumeUnit == .automatic {
            return "Automatic follows your region. \(example)"
        }
        return example
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        List { UnitsSection() }
    }
    .withPreviewEnvironment()
}
#endif
