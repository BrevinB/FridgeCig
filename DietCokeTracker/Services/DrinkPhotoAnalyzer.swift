import CoreGraphics
import Foundation
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

/// What a photo says the drink probably is.
struct DrinkPhotoSuggestion: Equatable {
    let type: DrinkType
    let brand: BeverageBrand?
}

#if canImport(FoundationModels)
/// Looks at a drink photo with the on-device Foundation Model (iOS 27+).
/// Unlike whole-image classification, it understands the scene, so a dog or a
/// person behind the drink doesn't get the photo rejected.
@available(iOS 27.0, *)
enum DrinkPhotoAnalyzer {
    struct Analysis {
        let containsDrink: Bool
        let suggestion: DrinkPhotoSuggestion?
    }

    /// Below this, the photo still counts as a drink but no type is suggested.
    private static let minimumSuggestionConfidence = 60

    static var isAvailable: Bool {
        let model = SystemLanguageModel.default
        return model.isAvailable && model.capabilities.contains(.vision)
    }

    /// Returns nil when the model can't give an answer (unavailable, refused,
    /// or errored), so the caller falls back to Vision classification.
    static func analyze(_ image: CGImage) async -> Analysis? {
        guard isAvailable else { return nil }

        let session = LanguageModelSession(model: .default) {
            """
            You look at photos people take of the drink they're about to log in a soda-tracking app.
            Focus only on the drink. People, pets, food and backgrounds in the photo DO NOT matter.
            Container guide:
            - Regular Can is a standard 12oz can. Mini Can is a short 7.5oz can. Tall Can is a 16oz can.
            - 20oz Bottle is a plastic bottle. 2 Liter is a large plastic bottle. Glass Bottle is a glass bottle.
            - McDonald's and Chick-fil-A cups have their logos printed on them; pick the size from the cup size.
            - Fountain Small/Medium/Large is any other paper or plastic fountain cup.
            - Glass with Ice is soda poured into a drinking glass.
            - Freestyle Machine is a Coca-Cola Freestyle dispenser screen.
            Use printed text such as "FL OZ", "2 L", or a restaurant name when you can read it.
            """
        }

        do {
            let response = try await session.respond(
                generating: DrinkPhotoReading.self,
                options: GenerationOptions(samplingMode: .greedy)
            ) {
                "Identify the drink in this photo."
                Attachment(image)
            }
            let reading = response.content
            AppLogger.general.debug("Photo analysis: drink=\(reading.containsDrink) container=\(reading.container) brand=\(reading.brand) confidence=\(reading.confidence)")
            return Analysis(
                containsDrink: reading.containsDrink,
                suggestion: suggestion(from: reading)
            )
        } catch {
            // Guardrail refusals land here too; never block the user over them.
            AppLogger.general.info("Photo analysis unavailable: \(error.localizedDescription)")
            return nil
        }
    }

    private static func suggestion(from reading: DrinkPhotoReading) -> DrinkPhotoSuggestion? {
        guard reading.containsDrink,
              reading.confidence >= minimumSuggestionConfidence,
              let type = DrinkType(rawValue: reading.container) else {
            return nil
        }
        return DrinkPhotoSuggestion(type: type, brand: BeverageBrand(rawValue: reading.brand))
    }

    @Generable
    struct DrinkPhotoReading {
        @Guide(description: "True if a soda or other drink is clearly visible anywhere in the photo, even if people or pets are also in it")
        var containsDrink: Bool

        @Guide(description: "The drink's container, or Unknown", .anyOf(DrinkType.allCases.map(\.rawValue) + ["Unknown"]))
        var container: String

        @Guide(description: "The brand if you can tell from the label or can color, or Unknown", .anyOf(BeverageBrand.allCases.map(\.rawValue) + ["Other", "Unknown"]))
        var brand: String

        @Guide(description: "How sure you are about the container, from 0 to 100", .range(0...100))
        var confidence: Int
    }
}
#endif
