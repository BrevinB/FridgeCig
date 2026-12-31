import Combine
import Foundation
import Photos
import UIKit
import os

/// Saves the photos of many drinks to the photo library in one go, as share cards or as
/// plain photos.
@MainActor
final class PhotoExporter: ObservableObject {
    enum Style: String, CaseIterable, Identifiable {
        case shareCards = "Share Cards"
        case photos = "Just Photos"

        var id: String { rawValue }
    }

    enum Phase: Equatable {
        case idle
        case running(done: Int, total: Int)
        case finished
        case photosAccessDenied
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var savedCount = 0
    /// Not on this phone and never shared, so there is no copy to export.
    @Published private(set) var unavailableCount = 0
    /// Couldn't be downloaded or saved this time; `Try Again` runs only these.
    @Published private(set) var failedEntries: [DrinkEntry] = []

    private var task: Task<Void, Never>?

    var isRunning: Bool {
        if case .running = phase { return true }
        return false
    }

    func start(_ entries: [DrinkEntry], style: Style, customization: ShareCustomization, activityService: ActivityFeedService) {
        savedCount = 0
        unavailableCount = 0
        run(entries, style: style, customization: customization, activityService: activityService)
    }

    func retryFailed(style: Style, customization: ShareCustomization, activityService: ActivityFeedService) {
        run(failedEntries, style: style, customization: customization, activityService: activityService)
    }

    func cancel() {
        task?.cancel()
    }

    private func run(_ entries: [DrinkEntry], style: Style, customization: ShareCustomization, activityService: ActivityFeedService) {
        guard !isRunning else { return }
        failedEntries = []
        phase = .running(done: 0, total: entries.count)

        task = Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                phase = .photosAccessDenied
                return
            }

            // iOS stops the work if the screen locks.
            UIApplication.shared.isIdleTimerDisabled = true
            defer { UIApplication.shared.isIdleTimerDisabled = false }

            // Oldest first, so they line up in order at the end of the photo library.
            let ordered = entries.sorted { $0.timestamp < $1.timestamp }
            for (index, entry) in ordered.enumerated() {
                if Task.isCancelled { break }
                await export(entry, style: style, customization: customization, activityService: activityService)
                phase = .running(done: index + 1, total: ordered.count)
            }
            phase = .finished
        }
    }

    private func export(_ entry: DrinkEntry, style: Style, customization: ShareCustomization, activityService: ActivityFeedService) async {
        switch await activityService.restoreEntryPhoto(for: entry, inBulk: true) {
        case .restored:
            break
        case .notShared:
            unavailableCount += 1
            return
        case .failed:
            if !Task.isCancelled { failedEntries.append(entry) }
            return
        }
        if Task.isCancelled { return }

        // Full-size images: free each one before the next.
        let data = autoreleasepool { Self.imageData(for: entry, style: style, customization: customization) }
        guard let data else {
            failedEntries.append(entry)
            return
        }
        do {
            try await Self.saveToLibrary(data)
            savedCount += 1
        } catch {
            AppLogger.photos.error("Failed to export photo: \(error.localizedDescription)")
            failedEntries.append(entry)
        }
    }

    private static func imageData(for entry: DrinkEntry, style: Style, customization: ShareCustomization) -> Data? {
        // The card reads the photo from disk: without it, it would render with no picture.
        guard let photo = entry.sharePhoto else { return nil }
        switch style {
        case .photos:
            if let filename = entry.photoFilename,
               let original = try? Data(contentsOf: PhotoStorage.photoURL(for: filename)) {
                return original
            }
            return photo.jpegData(compressionQuality: 0.95)
        case .shareCards:
            return ShareImageRenderer.shared
                .renderShareableContent(entry, customization: customization, scale: 1)?
                .jpegData(compressionQuality: 0.95)
        }
    }

    /// Off the main actor: Photos runs the change block on its own queue.
    private nonisolated static func saveToLibrary(_ data: Data) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }
}
