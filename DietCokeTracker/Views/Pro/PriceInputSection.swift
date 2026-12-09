import SwiftUI

/// Optional price for one drink. Left empty, the drink costs its type's
/// default price (if one is set), so most people never need to type here.
struct PriceInputSection: View {
    @Binding var priceText: String
    let type: DrinkType
    @ObservedObject private var priceBook = PriceBook.shared

    private var placeholder: String {
        if let price = priceBook.price(for: type) {
            return "\(PriceBook.format(price)) (your default)"
        }
        return "Optional"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "dollarsign.circle.fill")
                    .foregroundColor(.green)
                Text("Price")
                    .font(.headline)
                    .foregroundColor(.dietCokeCharcoal)
            }
            TextField(placeholder, text: $priceText)
                .keyboardType(.decimalPad)
                .padding(12)
                .background(Color(.systemBackground))
                .cornerRadius(8)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.green.opacity(0.3), lineWidth: 1))
                .accessibilityLabel("Price for this drink")
            Text("Only if this one cost something different. Set default prices in Stats → Spending.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(Color.dietCokeCardBackground)
        .cornerRadius(12)
    }
}
