import SwiftUI

struct AppearanceSection: View {
    var body: some View {
        Section {
            AppThemePicker()
            NavigationLink {
                AppIconPickerView()
            } label: {
                HStack(spacing: 14) {
                    SettingsIconBadge(systemImage: "app.badge.fill", tint: .dietCokeRed)
                    Text("App Icon")
                        .fontWeight(.medium)
                    Spacer()
                    Text(AppIconOption.current.rawValue)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Appearance")
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        List { AppearanceSection() }
    }
    .withPreviewEnvironment()
}
#endif
