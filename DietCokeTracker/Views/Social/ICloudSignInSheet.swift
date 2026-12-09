import SwiftUI
import UIKit

/// Friendly walkthrough shown when someone tries to create a profile without iCloud.
/// Re-checks iCloud automatically when the user comes back from Settings.
struct ICloudSignInSheet: View {
    @EnvironmentObject var cloudKitManager: CloudKitManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    /// Called once iCloud is available, after the sheet dismisses.
    var onReady: () -> Void

    @State private var isChecking = false
    @State private var stillUnavailable = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(Color.dietCokeRed.opacity(0.1))
                        .frame(width: 96, height: 96)
                    Image(systemName: "icloud.fill")
                        .font(.system(size: 42))
                        .foregroundColor(.dietCokeRed)
                }
                .padding(.top, 32)

                VStack(spacing: 8) {
                    Text("One quick step")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.dietCokeCharcoal)

                    Text("FridgeCig saves your profile with iCloud so friends can find you and you show up on the leaderboard. There's no extra account or password.")
                        .font(.subheadline)
                        .foregroundColor(.dietCokeDarkSilver)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 8)

                VStack(alignment: .leading, spacing: 16) {
                    StepRow(number: 1, text: "Open the **Settings** app.")
                    StepRow(number: 2, text: "Tap **your name** at the top. If it says **Sign in to your iPhone**, sign in with your Apple Account.")
                    StepRow(number: 3, text: "Tap **iCloud**, then make sure **FridgeCig** is turned on.")
                    StepRow(number: 4, text: "Come back here. We'll check automatically.")
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.dietCokeCardBackground)
                )

                if stillUnavailable {
                    Text("Still can't reach iCloud. Double-check the steps above, then try again.")
                        .font(.footnote)
                        .foregroundColor(.dietCokeRed)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 12) {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        HStack {
                            Image(systemName: "gearshape.fill")
                            Text("Open Settings")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.dietCokePrimary)

                    Button {
                        Task { await recheck() }
                    } label: {
                        HStack {
                            if isChecking {
                                ProgressView()
                            } else {
                                Text("I'm Signed In, Try Again")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.dietCokeSecondary)
                    .disabled(isChecking)

                    Button("Not Now") { dismiss() }
                        .font(.subheadline)
                        .foregroundColor(.dietCokeDarkSilver)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .onChange(of: scenePhase) { _, phase in
            // Returning from Settings: check quietly, without the "still can't" warning.
            if phase == .active {
                Task { await recheck(showFailure: false) }
            }
        }
    }

    private func recheck(showFailure: Bool = true) async {
        guard !isChecking else { return }
        isChecking = true
        await cloudKitManager.checkAccountStatus()
        isChecking = false

        if cloudKitManager.isAvailable {
            stillUnavailable = false
            dismiss()
            onReady()
        } else if showFailure {
            withAnimation { stillUnavailable = true }
        }
    }
}

private struct StepRow: View {
    let number: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.subheadline.weight(.bold))
                .foregroundColor(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.dietCokeRed))
            Text(text)
                .font(.subheadline)
                .foregroundColor(.dietCokeCharcoal)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
