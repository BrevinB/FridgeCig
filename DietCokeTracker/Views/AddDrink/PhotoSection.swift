import SwiftUI
import UIKit

/// Hero of the add-drink form. Before a photo it's the fizzy drink preview
/// with a "Snap your drink" button; after, the photo takes over the card with
/// the drink details on top.
struct PhotoSection: View {
    @Binding var capturedPhoto: UIImage?
    @Binding var showingCamera: Bool
    let type: DrinkType
    var brand: BeverageBrand = .dietCoke
    var specialEdition: SpecialEdition? = nil
    var customOunces: Double? = nil
    var rating: DrinkRating? = nil

    @StateObject private var verificationService = ImageVerificationService()
    @State private var pendingPhoto: UIImage?
    /// The photo being checked in the background; the check's result is
    /// dropped if the user has retaken or removed it by then.
    @State private var checkingPhoto: UIImage?
    @State private var showingVerificationAlert = false
    @State private var verificationMessage = ""

    var body: some View {
        VStack(spacing: 8) {
            if let photo = capturedPhoto {
                photoCard(photo)
            } else {
                SelectedDrinkPreview(
                    type: type,
                    brand: brand,
                    specialEdition: specialEdition,
                    customOunces: customOunces,
                    rating: rating,
                    onTakePhoto: openCamera,
                    isCameraAvailable: CameraView.isAvailable
                )

                Text("Optional. Photos can be shared on the Global feed.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .sheet(isPresented: $showingCamera) {
            CameraView(capturedImage: $pendingPhoto)
        }
        .onChange(of: pendingPhoto) { _, newPhoto in
            guard let photo = newPhoto else { return }
            verifyPhoto(photo)
        }
        .alert("Not a DC?", isPresented: $showingVerificationAlert) {
            Button("Use Anyway", role: .destructive) {}
            Button("Retake", role: .cancel) {
                withAnimation(.easeInOut(duration: 0.2)) { capturedPhoto = nil }
                openCamera()
            }
        } message: {
            Text(verificationMessage)
        }
    }

    private func photoCard(_ photo: UIImage) -> some View {
        Image(uiImage: photo)
            .resizable()
            .scaledToFill()
            .frame(height: 280)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(alignment: .bottom) {
                // Scrim keeps the drink details legible on any photo.
                LinearGradient(
                    colors: [.clear, .black.opacity(0.65)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(type.displayName)
                        .font(.title3)
                        .fontWeight(.bold)
                    HStack(spacing: 6) {
                        BrandIconView(brand: brand, size: DrinkIconSize.xs)
                        Text(brand.rawValue)
                        if let rating {
                            Text("·")
                            Image(systemName: rating.icon)
                            Text(rating.displayName)
                        }
                    }
                    .font(.caption.weight(.semibold))
                }
                .foregroundColor(.white)
                .padding(16)
            }
            .overlay(alignment: .topLeading) {
                // Small and out of the way: the form stays usable while the
                // photo is checked.
                if checkingPhoto != nil {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini).tint(.white)
                        Text("Checking…")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(12)
                    .transition(.opacity)
                    .accessibilityLabel("Checking your photo")
                }
            }
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 8) {
                    photoButton("Retake", systemImage: "camera.fill", action: openCamera)
                        .disabled(!CameraView.isAvailable)
                    photoButton("Remove", systemImage: "xmark") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            capturedPhoto = nil
                            checkingPhoto = nil
                        }
                    }
                }
                .padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    private func photoButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title == "Retake" ? "Retake photo" : "Remove photo")
    }

    private func openCamera() {
        if CameraView.isAvailable {
            showingCamera = true
        }
    }

    /// Shows the photo right away and checks it in the background, so the
    /// check never blocks logging.
    private func verifyPhoto(_ photo: UIImage) {
        withAnimation(.easeInOut(duration: 0.2)) {
            capturedPhoto = photo
        }
        pendingPhoto = nil

        guard ImageVerificationService.isAvailable else { return }

        withAnimation(.easeInOut(duration: 0.2)) { checkingPhoto = photo }
        Task {
            let result = await verificationService.verifyImage(photo)
            // Retaken or removed while we were looking: ignore this result.
            guard checkingPhoto === photo, capturedPhoto === photo else { return }
            withAnimation(.easeInOut(duration: 0.2)) { checkingPhoto = nil }

            if !result.isValid {
                verificationMessage = result.message
                showingVerificationAlert = true
            }
        }
    }
}

#if DEBUG
private struct PhotoSectionPreviewWrapper: View {
    @State private var photo: UIImage?
    @State private var showingCamera = false
    var body: some View {
        PhotoSection(capturedPhoto: $photo, showingCamera: $showingCamera, type: .regularCan)
            .padding()
    }
}

#Preview { PhotoSectionPreviewWrapper().withPreviewEnvironment() }
#endif
