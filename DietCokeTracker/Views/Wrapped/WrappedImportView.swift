import SwiftUI

/// Lets people who tracked drinks elsewhere (notes, tally marks…) add monthly
/// totals so their Wrapped covers the whole year. Totals only feed Wrapped.
struct WrappedImportView: View {
    let year: Int

    @EnvironmentObject private var importedStore: ImportedTotalsStore
    @EnvironmentObject private var store: DrinkStore
    @Environment(\.dismiss) private var dismiss

    @State private var month: Int
    @State private var brand: BeverageBrand = .dietCoke
    @State private var startingTotal = 0
    @State private var confirmingDone = false

    init(year: Int) {
        self.year = year
        _month = State(initialValue: 1)
    }

    /// Months before (and including) the one they started logging in, plus any month
    /// that already has imports so nothing becomes uneditable.
    private var availableMonths: [Int] {
        let importable = WrappedAvailability.importableMonths(year: year, entries: store.entries)
        let withImports = (1...12).filter { importedStore.monthTotal(year: year, month: $0) > 0 }
        return Array(Set(importable).union(withImports)).sorted()
    }

    private func monthName(_ m: Int) -> String { Calendar.current.monthSymbols[m - 1] }
    private func shortMonthName(_ m: Int) -> String { Calendar.current.shortMonthSymbols[m - 1] }

    /// Drinks already logged in the app for the selected month, so people don't add them twice.
    private var loggedThisMonth: Int {
        let calendar = Calendar.current
        guard let start = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else { return 0 }
        return store.entries.reduce(0) { $0 + ($1.timestamp >= start && $1.timestamp < end ? 1 : 0) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Tracked your drinks somewhere else before FridgeCig? Add your monthly totals and they'll show up in your \(String(year)) Wrapped.")
                        .font(.subheadline)
                        .foregroundColor(.dietCokeCharcoal)
                    Label("Only counts toward Wrapped. Your streak, badges and the leaderboard stay based on what you log.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundColor(.dietCokeDarkSilver)
                }

                Section {
                    monthPicker
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))

                    Picker("Drink", selection: $brand) {
                        ForEach(BeverageBrand.allCases) { brand in
                            Text(brand.rawValue).tag(brand)
                        }
                    }
                } footer: {
                    if loggedThisMonth > 0 {
                        Text("You logged \(loggedThisMonth) in the app in \(monthName(month)). Only add drinks you didn't log.")
                    }
                }

                ForEach(DrinkCategory.allCases) { category in
                    Section(category.rawValue) {
                        ForEach(category.types, id: \.self) { type in
                            CounterRow(
                                type: type,
                                count: importedStore.count(year: year, month: month, type: type, brand: brand)
                            ) { newValue in
                                importedStore.setCount(newValue, year: year, month: month, type: type, brand: brand)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        confirmingDone = true
                    } label: {
                        Label("That's Everything", systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .foregroundColor(.dietCokeRed)
                } header: {
                    Text("Don't see your exact drink? Pick the closest one. Restaurant, theme park and \"dirty\" Diet Cokes all fit under Fountain.")
                        .textCase(nil)
                        .padding(.bottom, 8)
                } footer: {
                    Text("Finished? Tap above and we'll tidy this away. Not done yet? Close and come back anytime.")
                }
            }
            .navigationTitle("Add \(String(year)) Drinks")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { summaryBar }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .confirmationDialog(
                "All your \(String(year)) drinks added?",
                isPresented: $confirmingDone,
                titleVisibility: .visible
            ) {
                Button("Yes, I'm Done") {
                    WrappedAvailability.markImportDone(year)
                    TelemetryService.wrappedImportFinished(year: year, drinks: importedStore.yearTotal(year))
                    dismiss()
                }
                Button("Keep Editing", role: .cancel) {}
            } message: {
                Text(importedStore.yearTotal(year) > 0
                     ? "You've added \(importedStore.yearTotal(year)). They'll stay in your Wrapped, and the add-drinks option will go away."
                     : "The add-drinks option will go away.")
            }
        }
        .onAppear {
            startingTotal = importedStore.yearTotal(year)
            month = availableMonths.first ?? 1
        }
        .onDisappear {
            let total = importedStore.yearTotal(year)
            if total != startingTotal {
                let months = availableMonths.filter { importedStore.monthTotal(year: year, month: $0) > 0 }.count
                TelemetryService.wrappedImportSaved(year: year, drinks: total, months: months)
            }
        }
    }

    // MARK: - Month picker

    private var monthPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(availableMonths, id: \.self) { m in
                        let total = importedStore.monthTotal(year: year, month: m)
                        Button {
                            withAnimation(.snappy) { month = m }
                        } label: {
                            VStack(spacing: 2) {
                                Text(shortMonthName(m))
                                    .font(.subheadline.weight(.semibold))
                                Text(total > 0 ? "\(total)" : " ")
                                    .font(.caption2.weight(.bold))
                                    .monospacedDigit()
                                    .opacity(total > 0 ? 1 : 0)
                            }
                            .frame(minWidth: 48)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(m == month ? Color.dietCokeRed : Color.dietCokeRed.opacity(0.08))
                            )
                            .foregroundColor(m == month ? .white : .dietCokeCharcoal)
                        }
                        .buttonStyle(.plain)
                        .id(m)
                        .accessibilityLabel("\(monthName(m))\(total > 0 ? ", \(total) added" : "")")
                        .accessibilityAddTraits(m == month ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: month) { _, m in
                withAnimation { proxy.scrollTo(m, anchor: .center) }
            }
        }
    }

    // MARK: - Summary

    private var summaryBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(monthName(month)): \(importedStore.monthTotal(year: year, month: month)) added")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.dietCokeCharcoal)
                Text("\(importedStore.yearTotal(year)) added for \(String(year))")
                    .font(.caption)
                    .foregroundColor(.dietCokeDarkSilver)
            }
            Spacer()
            if let next = availableMonths.first(where: { $0 > month }) {
                Button {
                    withAnimation(.snappy) { month = next }
                } label: {
                    Label("Next: \(shortMonthName(next))", systemImage: "chevron.right")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.dietCokeRed)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }
}

// MARK: - Counter row

private struct CounterRow: View {
    let type: DrinkType
    let count: Int
    let onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(type.displayName)
                    .font(.body)
                    .foregroundColor(.dietCokeCharcoal)
                Text(Volume.total(type.ounces))
                    .font(.caption)
                    .foregroundColor(.dietCokeDarkSilver)
            }

            Spacer()

            Button {
                onChange(count - 1)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title2)
                    .foregroundColor(count > 0 ? .dietCokeRed : .dietCokeSilver.opacity(0.5))
            }
            .buttonStyle(.borderless)
            .disabled(count == 0)
            .accessibilityLabel("Remove one \(type.displayName)")

            Text("\(count)")
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .frame(minWidth: 28)
                .foregroundColor(count > 0 ? .dietCokeCharcoal : .dietCokeDarkSilver)

            Button {
                onChange(count + 1)
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundColor(.dietCokeRed)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Add one \(type.displayName)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue("\(count)")
        .sensoryFeedback(.selection, trigger: count)
    }
}
