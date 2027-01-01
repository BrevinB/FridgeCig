import SwiftUI

/// Saves every drink photo to the photo library, with or without its share card.
struct PhotoExportView: View {
    @EnvironmentObject private var store: DrinkStore
    @EnvironmentObject private var activityService: ActivityFeedService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var exporter = PhotoExporter()

    @State private var style: PhotoExporter.Style = .shareCards
    @State private var range: DateRange = .allTime
    @State private var showBranding = true
    @State private var showUsername = true
    /// The newest drink whose photo is on this phone, to show what a card looks like.
    @State private var sample: DrinkEntry?

    private enum DateRange: String, CaseIterable, Identifiable {
        case allTime = "All Time"
        case thisYear = "This Year"
        case last30Days = "Last 30 Days"

        var id: String { rawValue }

        func contains(_ date: Date) -> Bool {
            let calendar = Calendar.current
            switch self {
            case .allTime:
                return true
            case .thisYear:
                return calendar.isDate(date, equalTo: Date(), toGranularity: .year)
            case .last30Days:
                return date >= calendar.date(byAdding: .day, value: -30, to: Date()) ?? Date()
            }
        }
    }

    private var entries: [DrinkEntry] {
        store.allEntries.filter { $0.hasPhoto && range.contains($0.timestamp) }
    }

    private var customization: ShareCustomization {
        ShareCustomization(showUsername: showUsername, showBranding: showBranding)
    }

    var body: some View {
        NavigationStack {
            Form {
                if style == .shareCards, let sample {
                    Section {
                        cardPreview(sample)
                            .frame(maxWidth: .infinity)
                    }
                    .listRowBackground(Color.clear)
                }

                optionsSection
                    .disabled(exporter.isRunning)

                statusSection
            }
            .navigationTitle("Export Photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .disabled(exporter.isRunning)
                }
            }
        }
        .interactiveDismissDisabled(exporter.isRunning)
        .onDisappear { exporter.cancel() }
        .task {
            sample = store.allEntries.first { $0.hasPhoto && $0.sharePhoto != nil }
        }
    }

    private var optionsSection: some View {
        Section {
            Picker("Style", selection: $style) {
                ForEach(PhotoExporter.Style.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            Picker("Drinks From", selection: $range) {
                ForEach(DateRange.allCases) { Text($0.rawValue).tag($0) }
            }

            if style == .shareCards {
                Toggle("FridgeCig Logo", isOn: $showBranding)
                Toggle("My Username", isOn: $showUsername)
            }
        } footer: {
            Text("Saved to your photo library, oldest first. Photos that aren't on this phone are downloaded from iCloud if you shared them.")
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        Section {
            switch exporter.phase {
            case .running(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1))) {
                    Text("Exporting \(done) of \(total)…")
                }
                Text("Keep FridgeCig open until this finishes.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Stop", role: .destructive) { exporter.cancel() }

            case .photosAccessDenied:
                Text("FridgeCig needs permission to add to your photo library.")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                exportButton

            case .finished:
                Label("Saved \(exporter.savedCount) to your photo library", systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green)
                if exporter.unavailableCount > 0 {
                    Text("\(exporter.unavailableCount) skipped: not on this phone, and never shared, so there's no copy in iCloud.")
                        .foregroundColor(.secondary)
                }
                if !exporter.failedEntries.isEmpty {
                    Text("\(exporter.failedEntries.count) couldn't be exported.")
                        .foregroundColor(.secondary)
                    Button("Try Those Again") {
                        exporter.retryFailed(style: style, customization: customization, activityService: activityService)
                    }
                }
                exportButton

            case .idle:
                exportButton
            }
        }
    }

    private var exportButton: some View {
        Button {
            exporter.start(entries, style: style, customization: customization, activityService: activityService)
        } label: {
            Text(entries.isEmpty ? "No Photos to Export" : "Export \(entries.count) to Photos")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
        }
        .disabled(entries.isEmpty)
    }

    private func cardPreview(_ entry: DrinkEntry) -> some View {
        let format = customization.format
        let scale = format.previewScale * 0.8
        return ShareCardView(content: entry, customization: customization)
            .scaleEffect(scale)
            .frame(width: format.width * scale, height: format.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .accessibilityLabel("Example share card")
    }
}

#Preview {
    PhotoExportView()
        .environmentObject(DrinkStore())
        .environmentObject(ActivityFeedService(cloudKitManager: CloudKitManager()))
}
