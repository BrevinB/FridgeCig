import Foundation
import UIKit
@preconcurrency import Vision
import os

/// Service to verify photos contain a beverage using Vision framework
@MainActor
class ImageVerificationService: ObservableObject {
    @Published var isVerifying = false
    @Published var lastVerificationResult: VerificationResult?

    struct VerificationResult {
        let isValid: Bool
        let confidence: Double
        let message: String
        let detectedLabels: [String]
        var suggestion: DrinkPhotoSuggestion? = nil
    }

    /// Exact Vision classifier labels that mean a drink is in the photo.
    /// Matched exactly, not by substring: "can" would otherwise match
    /// "canine" and "pop" would match "hippopotamus".
    nonisolated private static let beverageLabels: Set<String> = [
        "drink", "soda", "bottle", "wine_bottle", "cup", "mug", "drinking_glass",
        "straw_drinking", "juice", "liquid", "tea_drink", "container", "decanter",
        "beer", "cocktail", "coffee", "ice", "tableware"
    ]

    // MARK: - Safety Classification

    struct SafetyResult {
        let isSafe: Bool
        let flaggedCategories: [String]
    }

    /// Unsafe content keywords for global feed filtering
    private static let unsafeKeywords: [String] = [
        "nudity", "explicit", "lingerie", "sexual",
        "violence", "gore", "weapon", "drug"
    ]

    /// Classify an image for safety before allowing it into the global feed
    func classifyForSafety(_ image: UIImage) async -> SafetyResult {
        guard let cgImage = image.cgImage else {
            return SafetyResult(isSafe: true, flaggedCategories: [])
        }

        return await withCheckedContinuation { continuation in
            let request = VNClassifyImageRequest { request, error in
                if error != nil {
                    continuation.resume(returning: SafetyResult(isSafe: true, flaggedCategories: []))
                    return
                }

                guard let observations = request.results as? [VNClassificationObservation] else {
                    continuation.resume(returning: SafetyResult(isSafe: true, flaggedCategories: []))
                    return
                }

                var flagged: [String] = []
                for observation in observations where observation.confidence > 0.3 {
                    let identifier = observation.identifier.lowercased()
                    for keyword in Self.unsafeKeywords {
                        if identifier.contains(keyword) {
                            flagged.append("\(keyword) (\(String(format: "%.0f%%", observation.confidence * 100)))")
                            break
                        }
                    }
                }

                let isSafe = flagged.isEmpty
                if !isSafe {
                    AppLogger.general.warning("Image flagged for safety: \(flagged.joined(separator: ", "))")
                }
                continuation.resume(returning: SafetyResult(isSafe: isSafe, flaggedCategories: flagged))
            }

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: SafetyResult(isSafe: true, flaggedCategories: []))
                }
            }
        }
    }

    /// Check if Vision-based image verification is available
    static var isAvailable: Bool {
        return true
    }

    /// Verify that an image likely contains a beverage, and suggest which
    /// drink it is when the on-device model can tell.
    func verifyImage(_ image: UIImage) async -> VerificationResult {
        isVerifying = true
        defer { isVerifying = false }

        // Upright and small: Vision and the model ignore UIImage orientation,
        // and a full-resolution photo only slows them down.
        guard let cgImage = Self.preparedImage(image) else {
            return VerificationResult(
                isValid: true,
                confidence: 0.5,
                message: "Could not process image",
                detectedLabels: []
            )
        }

        #if canImport(FoundationModels)
        if #available(iOS 27.0, *), let analysis = await DrinkPhotoAnalyzer.analyze(cgImage) {
            let result = VerificationResult(
                isValid: analysis.containsDrink,
                confidence: analysis.containsDrink ? 0.9 : 0.1,
                message: analysis.containsDrink
                    ? "Looks like a drink!"
                    : "We couldn't spot a drink in this one. 📸",
                detectedLabels: [],
                suggestion: analysis.suggestion
            )
            lastVerificationResult = result
            return result
        }
        #endif

        let result = await Self.classify(cgImage)
        lastVerificationResult = result
        return result
    }

    private static func preparedImage(_ image: UIImage, maxDimension: CGFloat = 1024) -> CGImage? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return image.cgImage }
        let scale = min(1, maxDimension / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            .cgImage
    }

    /// Fallback for devices without the on-device model: whole-image
    /// classification. It can't locate the drink, so it only rejects a photo
    /// when nothing drink-related shows up at all.
    nonisolated private static func classify(_ cgImage: CGImage) async -> VerificationResult {
        await withCheckedContinuation { continuation in
            let request = VNClassifyImageRequest { request, error in
                guard error == nil,
                      let observations = request.results as? [VNClassificationObservation] else {
                    continuation.resume(returning: VerificationResult(
                        isValid: true,
                        confidence: 0.5,
                        message: "Verification failed",
                        detectedLabels: []
                    ))
                    return
                }
                continuation.resume(returning: analyzeClassifications(observations))
            }

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    AppLogger.general.error("Failed to perform Vision request: \(error.localizedDescription)")
                    continuation.resume(returning: VerificationResult(
                        isValid: true,
                        confidence: 0.5,
                        message: "Verification failed",
                        detectedLabels: []
                    ))
                }
            }
        }
    }

    nonisolated static func analyzeClassifications(_ observations: [VNClassificationObservation]) -> VerificationResult {
        let top = observations
            .filter { $0.confidence > 0.05 }
            .sorted { $0.confidence > $1.confidence }
            .prefix(30)
        let detectedLabels = top.map(\.identifier)
        AppLogger.general.debug("Vision detected: \(detectedLabels.prefix(10).joined(separator: ", "))")

        let beverageScore = top
            .filter { beverageLabels.contains($0.identifier) }
            .reduce(0.0) { $0 + Double($1.confidence) }

        if beverageScore > 0 {
            // Any drink signal wins, even if a dog or person dominates the shot.
            return VerificationResult(
                isValid: true,
                confidence: min(beverageScore, 1.0),
                message: "Looks like a drink!",
                detectedLabels: detectedLabels
            )
        }

        if let strongest = top.first, strongest.confidence >= 0.3 {
            let name = strongest.identifier.replacingOccurrences(of: "_", with: " ")
            return VerificationResult(
                isValid: false,
                confidence: Double(strongest.confidence),
                message: "That looks like \(name), not a DC! 📸",
                detectedLabels: detectedLabels
            )
        }

        return VerificationResult(
            isValid: true,
            confidence: 0.5,
            message: "We'll take your word for it!",
            detectedLabels: detectedLabels
        )
    }
}
