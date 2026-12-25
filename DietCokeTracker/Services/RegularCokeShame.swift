import Foundation

/// Copy for the Regular Coke "shame" feature. Teases brand disloyalty only:
/// never sugar, calories or anyone's body.
enum RegularCokeShame {
    /// Follows "Regular Coke" on the row under the brands.
    static let pickerTeaser = "we need to talk"
    static let pickerLine = "Regular Coke. We won't tell anyone. It won't count."

    // Posting it to Global is allowed. It's a confession.
    static let confessButton = "Confess to Global"
    static let confessCaption = "🚨 Everyone will see this. Everyone."
    static let privateCaption = "🤫 Just between you and the fridge. Or confess on Global."
    static let confessedTitle = "Confessed!"
    static let confessedLine = "It's off your chest and headed for the Global feed. Good luck."
    static let feedBadge = "🚨 STRAYED"

    static let verdicts = [
        "Posted willingly. Brave.",
        "The whole fridge has seen this.",
        "This could have stayed private.",
        "Confession accepted. Forgiveness pending.",
        "Somewhere, a silver can just fell over.",
        "We're all going to act normal about this."
    ]

    /// The line under a confession on the Global feed. Picked from the post's ID, so
    /// everyone sees the same one, on iPhone and Android.
    static func verdict(for postID: UUID) -> String {
        let sum = postID.uuidString.compactMap(\.hexDigitValue).reduce(0, +)
        return verdicts[sum % verdicts.count]
    }

    static let roasts = [
        "The fridge saw that.",
        "Diet Coke is choosing to believe this was a mistake.",
        "Logged. Your can collection has been notified.",
        "We'll pretend this never happened. Your stats already are.",
        "Bold move. Wrong can.",
        "Somewhere, a silver can sheds a single tear.",
        "This one's off the record. Like it never happened.",
        "Your streak didn't see a thing. We covered for you.",
        "A moment of weakness has been recorded.",
        "Respectfully: who hurt you?"
    ]

    /// A roast for the nth time someone strays (1-based), so repeats escalate a little.
    static func roast(strayNumber: Int) -> String {
        switch strayNumber {
        case ...1: return "First time? It happens. Once."
        case 10: return "Ten Regular Cokes. The fridge has called a meeting."
        case 25: return "Twenty-five. At this point it's a second family."
        default: return roasts[(strayNumber * 7) % roasts.count]
        }
    }

    static func strayedLine(_ count: Int) -> String {
        count == 1 ? "You strayed once. We forgive you." : "You strayed \(count) times. We're working through it."
    }
}
