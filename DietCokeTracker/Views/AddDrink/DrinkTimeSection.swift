import SwiftUI

/// "When" on the add screen. Defaults to now; expand to log a drink from earlier
/// (up to `EntryValidator.maxDaysInPast` days back) without editing it afterwards.
struct DrinkTimeSection: View {
    /// nil means "now", resolved at the moment the drink is added.
    @Binding var drinkTime: Date?
    @State private var isExpanded = false

    private var earliest: Date {
        Calendar.current.date(byAdding: .day, value: -EntryValidator.maxDaysInPast, to: Date()) ?? Date()
    }

    private var summary: String {
        guard let drinkTime else { return "Now" }
        let calendar = Calendar.current
        let time = drinkTime.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(drinkTime) { return "Today, \(time)" }
        if calendar.isDateInYesterday(drinkTime) { return "Yesterday, \(time)" }
        return drinkTime.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }

    private var pickerBinding: Binding<Date> {
        Binding(
            get: { drinkTime ?? Date() },
            set: { drinkTime = min($0, Date()) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
            } label: {
                HStack {
                    Image(systemName: "clock.fill")
                        .foregroundColor(.dietCokeRed)
                    Text("When")
                        .font(.headline)
                        .foregroundColor(.dietCokeCharcoal)
                    Spacer()
                    Text(summary)
                        .font(.subheadline)
                        .foregroundColor(drinkTime == nil ? .dietCokeDarkSilver : .dietCokeRed)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundColor(.dietCokeDarkSilver)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("When: \(summary)")
            .accessibilityHint("Change when you had this drink")

            if isExpanded {
                DatePicker(
                    "Drink time",
                    selection: pickerBinding,
                    in: earliest...Date(),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(.dietCokeRed)
                .transition(.opacity.combined(with: .move(edge: .top)))

                if drinkTime != nil {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { drinkTime = nil }
                    } label: {
                        Label("Reset to Now", systemImage: "arrow.counterclockwise")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.dietCokeRed)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(Color.dietCokeCardBackground)
        .cornerRadius(12)
    }
}
