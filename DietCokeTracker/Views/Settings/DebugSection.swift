#if DEBUG
import SwiftUI
import CloudKit

struct DebugSection: View {
    @EnvironmentObject var store: DrinkStore
    @EnvironmentObject var badgeStore: BadgeStore
    @EnvironmentObject var activityService: ActivityFeedService
    @EnvironmentObject var friendService: FriendConnectionService
    @EnvironmentObject var globalFeedService: GlobalFeedService
    @EnvironmentObject var identityService: IdentityService
    @EnvironmentObject var cloudKitManager: CloudKitManager
    @EnvironmentObject var purchaseService: PurchaseService
    @State private var simulatePro = PurchaseService.simulatesPro

    @State private var debugTestUserCode: String?
    @State private var isCreatingTestUser = false
    @State private var debugError: String?
    @State private var showingFakeDataAdded = false
    @State private var showingFriendRequestsAdded = false
    @State private var isRunningDiagnostic = false
    @State private var diagnosticResult: String?
    @State private var showingScreenshotDataAdded = false
    @State private var wrappedSample: YearWrapped?
    @State private var wrappedReal: WrappedYearItem?
    @AppStorage(WrappedDebugProfile.storageKey) private var wrappedProfile: WrappedDebugProfile = .off

    var body: some View {
        Group {
            proSection
            guideSection
            schemaSection
            screenshotSection
            wrappedSection
            debugTools
        }
        .alert("Screenshot Mode Enabled", isPresented: $showingScreenshotDataAdded) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Added curated data for App Store screenshots:\n• 14-day streak with \(store.entries.count) drinks\n• \(badgeStore.earnedCount) badges unlocked\n• \(activityService.activities.count) activity feed items\n• \(friendService.friends.count) friends")
        }
        .alert("Fake Data Added", isPresented: $showingFakeDataAdded) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Added \(friendService.friends.count) fake friends and \(activityService.activities.count) activity items. Go to Social tab to see them!")
        }
        .alert("Friend Requests Simulated", isPresented: $showingFriendRequestsAdded) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Added \(friendService.pendingRequests.count) fake friend requests. Go to Social → Friends tab to see and accept them!")
        }
    }

    private var screenshotSection: some View {
        Section {
            Button {
                populateScreenshotData()
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color.purple.opacity(0.3), Color.pink.opacity(0.2)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 40, height: 40)
                        Image(systemName: "camera.fill")
                            .foregroundColor(.purple)
                            .font(.system(size: 16, weight: .medium))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Screenshot Mode")
                            .fontWeight(.semibold)
                            .foregroundColor(.purple)
                        Text("Populate curated data for App Store screenshots")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Button(role: .destructive) {
                clearScreenshotData()
            } label: {
                HStack {
                    Image(systemName: "camera.badge.xmark").foregroundColor(.red)
                    Text("Clear Screenshot Data")
                }
            }
        } header: {
            Text("App Store Screenshots")
        } footer: {
            Text("Populates realistic data optimized for App Store screenshots: 14-day streak, badges, activity feed, and friends.")
        }
    }

    private var proSection: some View {
        Section {
            // Custom binding, not onChange: only a real tap should change Pro.
            Toggle(isOn: Binding(
                get: { simulatePro },
                set: { on in
                    simulatePro = on
                    Task { await purchaseService.setSimulatedPro(on) }
                }
            )) {
                HStack(spacing: 12) {
                    Image(systemName: "crown.fill").foregroundColor(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Simulate Pro").fontWeight(.semibold)
                        Text(purchaseService.isPremium ? "Pro is on" : "Free")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
        } header: {
            Text("Pro")
        } footer: {
            Text("Unlocks every Pro feature in this debug build, widgets and Watch included. Turning it off goes back to your real RevenueCat status. Never ships: debug builds only.")
        }
    }

    @State private var schemaStatus: String?
    @State private var isPreparingSchema = false

    /// CloudKit only adds a field to a record type when a record with that field is
    /// saved in the Development environment (which debug builds use). This saves a
    /// throwaway drink carrying every field added since the last release, then deletes
    /// it. Afterwards: CloudKit Console → Schema → Deploy Schema Changes to Production.
    private var schemaSection: some View {
        Section {
            Button {
                Task { await prepareSchema() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "icloud.and.arrow.up").foregroundColor(.blue)
                    Text("Create New CloudKit Fields").fontWeight(.semibold)
                    Spacer()
                    if isPreparingSchema { ProgressView() }
                }
            }
            .disabled(isPreparingSchema)
            if let schemaStatus {
                Text(schemaStatus).font(.caption).foregroundColor(.secondary)
            }
        } header: {
            Text("CloudKit Schema")
        } footer: {
            Text("Adds DrinkEntry.price, DrinkEntry.placeName and ActivityItem.reactions to the Development schema using a throwaway drink and post that are deleted right away. Then deploy in CloudKit Console: Schema → Deploy Schema Changes → Production. Do this before each release that adds fields.")
        }
    }

    private func prepareSchema() async {
        isPreparingSchema = true
        defer { isPreparingSchema = false }
        let probe = DrinkEntry(type: .regularCan, note: "schema probe", price: 1.25, placeName: "Schema Probe")
        let record = probe.toCKRecord()
        // A throwaway post carrying a reaction, for ActivityItem.reactions (public database).
        let post = ActivityItem(
            userID: "schema-probe", displayName: "Schema Probe", type: .drinkLog,
            payload: ActivityPayload(), cheersCount: 1, cheersUserIDs: ["schema-probe-2"],
            reactionEntries: ["schema-probe-2|fire"], visibility: .onlyMe
        ).toCKRecord()
        do {
            try await cloudKitManager.saveToPrivate(record)
            try await cloudKitManager.deleteFromPrivate(recordID: record.recordID)
            try await cloudKitManager.saveToPublic(post)
            try await cloudKitManager.deleteFromPublic(recordID: post.recordID)
            schemaStatus = "Done: DrinkEntry.price, DrinkEntry.placeName and ActivityItem.reactions exist in Development. Now deploy to Production in CloudKit Console."
        } catch {
            schemaStatus = "Failed: \(error.localizedDescription). Are you signed in to iCloud on this device?"
        }
    }

    @AppStorage("debugGuideLocation") private var fakeGuideLocation = ""
    @AppStorage("todayGuideDismissed") private var todayGuideDismissed = ""

    /// Places to pretend you're standing in, for the guide and the Today card.
    private static let fakeGuidePlaces: [(title: String, coordinate: String)] = [
        ("Off (real location)", ""),
        ("Times Square McDonald's", "40.7580,-73.9855"),
    ]

    private var guideSection: some View {
        Section {
            Picker(selection: $fakeGuideLocation) {
                ForEach(Self.fakeGuidePlaces, id: \.coordinate) { Text($0.title).tag($0.coordinate) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "location.fill.viewfinder").foregroundColor(.green)
                    Text("Fake guide location").fontWeight(.semibold)
                }
            }
            Button("Show Today card again") { todayGuideDismissed = "" }
        } header: {
            Text("Restaurant Guide")
        } footer: {
            Text("Pretends you're standing there, for the guide, Add Drink's \"Where from?\" and the Today card. Reopen a screen to pick it up. Reports you make still go to the live guide, so undo or delete them after testing.")
        }
    }

    private var wrappedSection: some View {
        Section {
            Picker("Test data", selection: $wrappedProfile) {
                ForEach(WrappedDebugProfile.allCases) { Text($0.title).tag($0) }
            }

            Button {
                wrappedSample = WrappedSampleData.make()
            } label: {
                HStack {
                    Image(systemName: "play.rectangle.fill").foregroundColor(.dietCokeRed)
                    Text("Preview Wrapped (sample year)")
                }
            }
            .fullScreenCover(item: $wrappedSample) { WrappedStoryView(wrapped: $0) }

            Button {
                wrappedReal = WrappedYearItem(year: Calendar.current.component(.year, from: Date()))
            } label: {
                HStack {
                    Image(systemName: "play.rectangle").foregroundColor(.dietCokeRed)
                    Text("Open Wrapped (this year)")
                }
            }
            .fullScreenCover(item: $wrappedReal) { WrappedContainerView(year: $0.year) }

            Button {
                WrappedAvailability.resetSeen(Calendar.current.component(.year, from: Date()))
                WrappedAvailability.resetSeen(Calendar.current.component(.year, from: Date()) - 1)
            } label: {
                HStack {
                    Image(systemName: "arrow.uturn.backward").foregroundColor(.dietCokeRed)
                    Text("Reset Wrapped \"NEW\" tag")
                }
            }
        } header: {
            Text("Wrapped")
        } footer: {
            Text("With test data on, the Wrapped card shows on Home and Stats all year and plays the fake year. Your real drinks, iCloud data, widgets and Watch are not touched. Set back to Off when done.")
        }
    }

    private var debugTools: some View {
        Section {
            if let identity = identityService.currentIdentity {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your User ID (for debugging)")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    HStack {
                        Text(identity.userIDString)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.dietCokeRed)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            UIPasteboard.general.string = identity.userIDString
                        } label: {
                            Image(systemName: "doc.on.doc").foregroundColor(.blue)
                        }
                    }

                    Text("Friend Code: \(identity.friendCode)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }

            Button {
                populateFakeData()
            } label: {
                HStack {
                    Image(systemName: "person.3.fill").foregroundColor(.blue)
                    Text("Populate Fake Friends & Feed")
                }
            }

            Button {
                globalFeedService.addFakeItems()
            } label: {
                HStack {
                    Image(systemName: "globe").foregroundColor(.teal)
                    Text("Populate Fake Global Feed")
                }
            }

            Button {
                simulateFriendRequests()
            } label: {
                HStack {
                    Image(systemName: "person.badge.clock.fill").foregroundColor(.orange)
                    Text("Simulate Friend Requests")
                }
            }

            Button {
                createTestUser()
            } label: {
                HStack {
                    if isCreatingTestUser {
                        ProgressView().padding(.trailing, 8)
                    }
                    Image(systemName: "person.badge.plus").foregroundColor(.green)
                    Text("Create CloudKit Test User")
                }
            }
            .disabled(isCreatingTestUser)

            Button(role: .destructive) {
                clearFakeData()
            } label: {
                HStack { Image(systemName: "trash"); Text("Clear Fake Data") }
            }

            Button {
                runFriendRequestDiagnostic()
            } label: {
                HStack {
                    if isRunningDiagnostic { ProgressView().padding(.trailing, 8) }
                    Image(systemName: "stethoscope").foregroundColor(.purple)
                    Text("Diagnose Friend Requests")
                }
            }
            .disabled(isRunningDiagnostic)

            Button {
                runActivityDiagnostic()
            } label: {
                HStack {
                    Image(systemName: "list.bullet.rectangle").foregroundColor(.cyan)
                    Text("Diagnose Activity Feed")
                }
            }

            if let result = diagnosticResult {
                Text(result)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }

            if let code = debugTestUserCode {
                HStack {
                    Text("Friend Code:")
                    Spacer()
                    Text(code).fontWeight(.bold).foregroundColor(.dietCokeRed)
                }
            }

            if let error = debugError {
                Text(error).foregroundColor(.red).font(.caption)
            }

            if friendService.isUsingFakeData {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                    Text("Fake data active").foregroundColor(.green)
                    Spacer()
                    Text("\(friendService.friends.count) friends, \(activityService.activities.count) activities")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            if globalFeedService.isUsingFakeData {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                    Text("Fake Global feed active").foregroundColor(.green)
                    Spacer()
                    Text("\(globalFeedService.items.count) photos")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        } header: {
            Text("Debug")
        } footer: {
            Text("Populate fake friends, activity and Global feed photos for testing. Data is local only, resets on app restart.")
        }
    }

    // MARK: - Actions

    private func populateScreenshotData() {
        ScreenshotDataManager.shared.populateScreenshotData(
            drinkStore: store,
            badgeStore: badgeStore,
            activityService: activityService,
            friendService: friendService
        )
        showingScreenshotDataAdded = true
    }

    private func clearScreenshotData() {
        ScreenshotDataManager.shared.clearAllData(
            drinkStore: store,
            badgeStore: badgeStore,
            activityService: activityService,
            friendService: friendService
        )
    }

    private func populateFakeData() {
        friendService.addFakeFriends()
        activityService.addTestActivities()
        showingFakeDataAdded = true
    }

    private func clearFakeData() {
        friendService.clearFakeFriends()
        friendService.clearFakePendingRequests()
        activityService.clearTestActivities()
        Task { await globalFeedService.clearFakeItems() }
    }

    private func simulateFriendRequests() {
        guard let userID = identityService.currentIdentity?.userIDString else { return }
        friendService.addFakePendingRequests(targetUserID: userID)
        showingFriendRequestsAdded = true
    }

    private func runActivityDiagnostic() {
        isRunningDiagnostic = true
        diagnosticResult = nil

        Task {
            var result = "Activity Feed Diagnostic\n========================\n\n"
            do {
                let allRecords = try await cloudKitManager.fetchFromPublic(
                    recordType: "ActivityItem",
                    predicate: NSPredicate(value: true),
                    limit: 20
                )
                result += "Total ActivityItem records in CloudKit: \(allRecords.count)\n\n"

                for record in allRecords {
                    let userID = record["userID"] as? String ?? "nil"
                    let displayName = record["displayName"] as? String ?? "nil"
                    let type = record["type"] as? String ?? "nil"
                    let timestamp = record["timestamp"] as? Date
                    let timeStr = timestamp?.formatted(date: .abbreviated, time: .shortened) ?? "nil"
                    result += "• \(displayName) (\(type)) at \(timeStr)\n"
                    result += "  userID: \(userID.prefix(8))...\n"
                }
                if allRecords.isEmpty {
                    result += "No ActivityItem records found in CloudKit.\nActivities may not be saving properly."
                }
            } catch {
                result += "ERROR: \(error.localizedDescription)"
            }

            await MainActor.run {
                diagnosticResult = result
                isRunningDiagnostic = false
                AppLogger.general.debug("\(result)")
            }
        }
    }

    private func runFriendRequestDiagnostic() {
        isRunningDiagnostic = true
        diagnosticResult = nil

        Task {
            guard let userID = identityService.currentIdentity?.userIDString else {
                await MainActor.run {
                    diagnosticResult = "ERROR: No identity found"
                    isRunningDiagnostic = false
                }
                return
            }

            var result = "My userID: \(userID)\n"

            do {
                let allPendingRecords = try await cloudKitManager.fetchFromPublic(
                    recordType: "FriendConnection",
                    predicate: NSPredicate(format: "status == %@", "pending"),
                    limit: 50
                )

                result += "Total pending requests in CloudKit: \(allPendingRecords.count)\n\n"

                for record in allPendingRecords {
                    let requesterID = record["requesterID"] as? String ?? "nil"
                    let targetID = record["targetID"] as? String ?? "nil"
                    let status = record["status"] as? String ?? "nil"
                    let isForMe = targetID == userID
                    result += "• req:\(requesterID.prefix(8))... → tgt:\(targetID.prefix(8))... (\(status)) \(isForMe ? "← FOR ME!" : "")\n"
                }

                if allPendingRecords.isEmpty {
                    result += "No pending requests found in CloudKit at all.\n"
                }

                let myPendingRecords = try await cloudKitManager.fetchPendingRequests(forUserID: userID)
                result += "\nPending requests for MY userID: \(myPendingRecords.count)"
            } catch {
                result += "ERROR: \(error.localizedDescription)"
            }

            await MainActor.run {
                diagnosticResult = result
                isRunningDiagnostic = false
                AppLogger.general.debug("\(result)")
            }
        }
    }

    private func createTestUser() {
        isCreatingTestUser = true
        debugError = nil
        debugTestUserCode = nil

        Task {
            do {
                let testID = UUID()
                let friendCode = CloudKitManager.generateFriendCode()

                let record = CKRecord(recordType: "UserProfile")
                record["userID"] = testID.uuidString
                record["displayName"] = "Test User \(Int.random(in: 100...999))"
                record["friendCode"] = friendCode
                record["username"] = "testuser\(Int.random(in: 1000...9999))"
                record["isPublic"] = 1
                record["currentStreak"] = Int.random(in: 1...10)
                record["weeklyDrinks"] = Int.random(in: 5...30)
                record["weeklyOunces"] = Double.random(in: 50...300)
                record["monthlyDrinks"] = Int.random(in: 20...100)
                record["monthlyOunces"] = Double.random(in: 200...1000)
                record["allTimeDrinks"] = Int.random(in: 50...500)
                record["allTimeOunces"] = Double.random(in: 500...5000)
                record["statsUpdatedAt"] = Date()
                record["entryCount"] = Int.random(in: 50...500)
                record["averageOuncesPerEntry"] = 12.0
                record["isSuspicious"] = 0

                try await cloudKitManager.saveToPublic(record)

                await MainActor.run {
                    debugTestUserCode = friendCode
                    isCreatingTestUser = false
                }
            } catch {
                await MainActor.run {
                    debugError = error.localizedDescription
                    isCreatingTestUser = false
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        List { DebugSection() }
    }
    .withPreviewEnvironment()
}
#endif
