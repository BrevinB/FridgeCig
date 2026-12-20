import SwiftUI

struct HealthSection: View {
    @EnvironmentObject var purchaseService: PurchaseService
    @StateObject private var healthKitManager = HealthKitManager.shared
    @Binding var showingHealthKitPaywall: Bool
    @State private var isRequestingHealthKit = false

    var body: some View {
        Section {
            if healthKitManager.isHealthKitAvailable {
                caffeineRow
                if healthKitManager.isAuthorized && healthKitManager.isAutoLogEnabled {
                    waterRow
                }
            } else {
                unavailableRow
            }
        } header: {
            Text("Health")
        } footer: {
            if healthKitManager.isHealthKitAvailable && healthKitManager.isAuthorized && healthKitManager.isAutoLogEnabled {
                Text(healthKitManager.isWaterLogEnabled
                     ? "Caffeine (Diet Coke 46mg, Coke Zero 34mg per 12 oz) and fluid ounces from your drinks are logged to Apple Health."
                     : "Caffeine from your drinks (Diet Coke 46mg, Coke Zero 34mg per 12 oz) is logged to Apple Health.")
            }
        }
        .task { await healthKitManager.updateAuthorizationStatus() }
    }

    // Bindings, not .onChange: the switches only react to the person flipping them.
    private var caffeineOn: Binding<Bool> {
        Binding(
            get: { healthKitManager.isAutoLogEnabled && healthKitManager.isAuthorized },
            set: { on in
                if !on { healthKitManager.isAutoLogEnabled = false; return }
                authorizeThen { healthKitManager.isAutoLogEnabled = healthKitManager.isAuthorized }
            }
        )
    }

    private var waterOn: Binding<Bool> {
        Binding(
            get: { healthKitManager.isWaterLogEnabled && healthKitManager.isWaterAuthorized },
            set: { on in
                if !on { healthKitManager.isWaterLogEnabled = false; return }
                // People who allowed caffeine before 2.6.0 haven't been asked about Water yet.
                authorizeThen { healthKitManager.isWaterLogEnabled = healthKitManager.isWaterAuthorized }
            }
        )
    }

    private var caffeineRow: some View {
        row(icon: "heart.text.square.fill", tint: .red, title: "Sync to Apple Health",
            subtitle: "Auto-log caffeine intake", isOn: caffeineOn)
    }

    private var waterRow: some View {
        row(icon: "drop.fill", tint: .blue, title: "Log Fluid Intake",
            subtitle: "Count drinks toward Water in Health", isOn: waterOn)
    }

    private func row(icon: String, tint: Color, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            SettingsIconBadge(systemImage: icon, tint: tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if isRequestingHealthKit {
                ProgressView()
            } else {
                Toggle(title, isOn: isOn).labelsHidden()
            }
        }
    }

    private var unavailableRow: some View {
        HStack(spacing: 14) {
            SettingsIconBadge(systemImage: "heart.slash.fill", tint: .gray)

            VStack(alignment: .leading, spacing: 2) {
                Text("Apple Health")
                    .fontWeight(.medium)
                    .foregroundColor(.secondary)

                Text("Not available on this device")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    /// Asks for Health access (only shows a sheet for types not yet asked about), then runs `done`.
    private func authorizeThen(_ done: @escaping () -> Void) {
        isRequestingHealthKit = true
        Task {
            try? await healthKitManager.requestAuthorization()
            done()
            isRequestingHealthKit = false
        }
    }
}

struct ProBadge: View {
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "crown.fill")
                .font(.system(size: 8))
            Text("PRO")
                .font(.system(size: 9, weight: .bold))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(
            LinearGradient(
                colors: [Color(red: 1.0, green: 0.84, blue: 0.0), Color(red: 0.9, green: 0.7, blue: 0.0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(Capsule())
    }
}

#if DEBUG
private struct HealthSectionPreviewWrapper: View {
    @State private var showing = false
    var body: some View {
        NavigationStack {
            List {
                HealthSection(showingHealthKitPaywall: $showing)
            }
        }
    }
}

#Preview { HealthSectionPreviewWrapper().withPreviewEnvironment() }
#Preview("Pro badge") { ProBadge().padding() }
#endif
