import SwiftUI

// MARK: - Stats card

/// Stats → Spending. Pro sees the numbers; everyone else sees them blurred.
struct SpendingSection: View {
    @EnvironmentObject private var store: DrinkStore
    @ObservedObject private var priceBook = PriceBook.shared
    @State private var showingPrices = false

    private enum Period: String, CaseIterable, Identifiable {
        case week = "Week", month = "Month", year = "Year", all = "All Time"
        var id: String { rawValue }
    }

    @State private var period: Period = .month

    private func entries(in period: Period) -> [DrinkEntry] {
        let calendar = Calendar.current
        let now = Date()
        switch period {
        case .week: return store.entries.filter { calendar.isDate($0.timestamp, equalTo: now, toGranularity: .weekOfYear) }
        case .month: return store.entries.filter { calendar.isDate($0.timestamp, equalTo: now, toGranularity: .month) }
        case .year: return store.entries.filter { calendar.isDate($0.timestamp, equalTo: now, toGranularity: .year) }
        case .all: return store.entries
        }
    }

    var body: some View {
        ProSectionCard(title: "Spending", icon: "dollarsign.circle.fill", tint: .green) {
            ProGate(feature: .spending) {
                if priceBook.hasAnyPrice || store.entries.contains(where: { $0.price != nil }) {
                    summary
                } else {
                    setupPrompt
                }
            }
        }
        .sheet(isPresented: $showingPrices) {
            DrinkPricesView()
        }
    }

    private var setupPrompt: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What does your habit cost?")
                .font(.title3.weight(.bold))
            Text("Set a price for the drinks you usually get. Every drink you've already logged counts, so your totals show up right away.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                showingPrices = true
            } label: {
                Label("Set Prices", systemImage: "tag.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.green))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
    }

    private var summary: some View {
        let spending = SpendingSummary(entries: entries(in: period))
        return VStack(alignment: .leading, spacing: 14) {
            Picker("Period", selection: $period) {
                ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 2) {
                Text(PriceBook.format(spending.total))
                    .font(.system(size: 40, weight: .black, design: .rounded))
                    .foregroundStyle(.green)
                    .contentTransition(.numericText())
                if let average = spending.averagePerDrink {
                    Text("\(spending.pricedCount) drinks · \(PriceBook.format(average)) each on average")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if !spending.byType.isEmpty {
                VStack(spacing: 8) {
                    ForEach(spending.byType.prefix(4), id: \.type) { row in
                        HStack {
                            Text(row.type.displayName)
                                .font(.subheadline)
                            Spacer()
                            Text("\(row.count)×")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(PriceBook.format(row.total))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }
            }

            HStack {
                if spending.unpricedCount > 0 {
                    Text("\(spending.unpricedCount) drinks have no price yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Edit Prices") { showingPrices = true }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            }
        }
    }
}

// MARK: - Default prices

/// Default price per drink type. Types the person actually logs come first.
struct DrinkPricesView: View {
    @EnvironmentObject private var store: DrinkStore
    @ObservedObject private var priceBook = PriceBook.shared
    @Environment(\.dismiss) private var dismiss
    @State private var texts: [DrinkType: String] = [:]
    @State private var showingAll = false

    private var typesByUse: [DrinkType] {
        let counts = Dictionary(grouping: store.entries, by: \.type).mapValues(\.count)
        return DrinkType.allCases.sorted { (counts[$0] ?? 0) > (counts[$1] ?? 0) }
    }

    private var usedTypes: [DrinkType] {
        let used = Set(store.entries.map(\.type))
        return typesByUse.filter { used.contains($0) }
    }

    private var shownTypes: [DrinkType] {
        showingAll || usedTypes.isEmpty ? typesByUse : usedTypes
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(shownTypes) { type in
                        HStack {
                            Text(type.displayName)
                            Spacer()
                            TextField("Price", text: binding(for: type))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                        }
                    }
                    if !showingAll && !usedTypes.isEmpty && usedTypes.count < DrinkType.allCases.count {
                        Button("Show All Drink Types") { showingAll = true }
                    }
                } header: {
                    Text(usedTypes.isEmpty || showingAll ? "Default price" : "Drinks you log")
                } footer: {
                    Text("Drinks without their own price use these, including ones you've already logged. To price a single drink, use More Details when you log it.")
                }
            }
            .navigationTitle("Prices")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        save()
                        dismiss()
                    }
                }
            }
            .onAppear {
                for (type, price) in priceBook.prices {
                    texts[type] = String(format: "%.2f", price)
                }
            }
        }
    }

    private func binding(for type: DrinkType) -> Binding<String> {
        Binding(get: { texts[type] ?? "" }, set: { texts[type] = $0 })
    }

    private func save() {
        for type in DrinkType.allCases {
            let text = texts[type] ?? ""
            priceBook.setPrice(text.isEmpty ? nil : PriceBook.parse(text), for: type)
        }
    }
}
