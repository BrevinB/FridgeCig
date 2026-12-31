import SwiftUI

struct GlobalFeedDetailView: View {
    @EnvironmentObject var activityService: ActivityFeedService
    @EnvironmentObject var friendService: FriendConnectionService
    @EnvironmentObject var globalFeedService: GlobalFeedService
    @EnvironmentObject var identityService: IdentityService
    @EnvironmentObject var store: DrinkStore
    @EnvironmentObject var purchaseService: PurchaseService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let item: ActivityItem
    let photo: UIImage?

    @State private var showingReportSheet = false
    @State private var showingBlockAlert = false
    @State private var hasBlocked = false
    @State private var showCheersAnimation = false
    @State private var isLoadingProfile = false
    @State private var navigationPath = NavigationPath()
    @State private var userProfile: UserProfile?
    @State private var showingShare = false

    private var isMine: Bool { item.userID == activityService.myUserID }

    /// The drink this photo was posted from, if it's still in your history.
    private var myEntry: DrinkEntry? {
        guard isMine, let id = item.payload.drinkEntryID else { return nil }
        return store.allEntries.first { $0.id.uuidString == id }
    }

    private var hasCheered: Bool {
        activityService.hasUserCheered(item)
    }

    private var backgroundColor: Color {
        colorScheme == .dark
            ? Color(red: 0.08, green: 0.08, blue: 0.10)
            : Color(red: 0.96, green: 0.96, blue: 0.97)
    }

    private var noteBackground: Color {
        colorScheme == .dark ? Color(white: 0.12) : Color(.systemGray6)
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(spacing: 0) {
                    photoSection
                    infoSection
                }
            }
            .background(backgroundColor.ignoresSafeArea())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        // Plain glyph: the iOS 26 toolbar already draws the glass circle.
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.dietCokeDarkSilver)
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    if isMine {
                        // Your own photo: share it as a card (with your invite link).
                        Button {
                            TelemetryService.inviteShared(source: "globalPhoto")
                            showingShare = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color.dietCokeDarkSilver)
                        }
                        .accessibilityLabel("Share")
                    } else {
                    Menu {
                        Button(role: .destructive) {
                            showingReportSheet = true
                        } label: {
                            Label("Report", systemImage: "exclamationmark.triangle")
                        }

                        Button(role: .destructive) {
                            showingBlockAlert = true
                        } label: {
                            Label("Block User", systemImage: "hand.raised")
                        }
                    } label: {
                        // Plain glyph: the iOS 26 toolbar already draws the glass circle.
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.dietCokeDarkSilver)
                    }
                    }
                }
            }
            .sheet(isPresented: $showingShare) {
                if let entry = myEntry {
                    SharePreviewSheet(
                        content: entry,
                        isPresented: $showingShare,
                        isPremium: purchaseService.isPremium,
                        // The posted photo, in case the local copy is gone.
                        availablePhotos: entry.sharePhoto == nil ? [photo].compactMap { $0 } : []
                    )
                } else {
                    // Drink deleted from history: share the photo itself with the invite link.
                    ShareSheet(items: ([photo].compactMap { $0 } as [Any]) + [ShareCardService.shareCaption(for: nil)])
                        .presentationDetents([.medium, .large])
                }
            }
            .sheet(isPresented: $showingReportSheet) {
                ReportContentSheet(
                    activityID: item.id.uuidString,
                    reportedUserID: item.userID,
                    onReported: {
                        dismiss()
                    }
                )
            }
            .alert("Block User", isPresented: $showingBlockAlert) {
                Button("Block", role: .destructive) {
                    Task {
                        await blockUser()
                    }
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("Block \(item.displayName)? Their photos will no longer appear in your Global feed.")
            }
            .navigationDestination(for: UserProfile.self) { profile in
                FriendDetailView(friend: profile)
            }
        }
    }

    // MARK: - Photo Section

    private var photoSection: some View {
        ZStack {
            if let photo = photo {
                Image(uiImage: photo)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                photoPlaceholder
            }

            if showCheersAnimation {
                cheersOverlay
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .onTapGesture(count: 2) {
            doubleTapCheers()
        }
    }

    private var photoPlaceholder: some View {
        let fillColor = colorScheme == .dark ? Color(white: 0.15) : Color.gray.opacity(0.12)
        return RoundedRectangle(cornerRadius: 16)
            .fill(fillColor)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.title)
                        .foregroundColor(.dietCokeDarkSilver)
                    Text("Photo unavailable")
                        .font(.caption)
                        .foregroundColor(.dietCokeDarkSilver)
                }
            }
    }

    private var cheersOverlay: some View {
        Image(systemName: "hands.clap.fill")
            .font(.system(size: 64))
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.3), radius: 8)
            .scaleEffect(showCheersAnimation ? 1.0 : 0.5)
            .opacity(showCheersAnimation ? 1 : 0)
            .transition(.scale.combined(with: .opacity))
    }

    // MARK: - Info Section

    private var infoSection: some View {
        VStack(spacing: 16) {
            userInfoRow
            if item.isStray { strayVerdict }
            drinkDetailsView
            noteView
            hintText
        }
        .padding(.horizontal)
        .padding(.top, 16)
        .padding(.bottom, 24)
    }

    private var strayVerdict: some View {
        HStack(spacing: 10) {
            BrandIconView(brand: .regularCoke, size: DrinkIconSize.sm)
            VStack(alignment: .leading, spacing: 2) {
                Text("That's a Regular Coke.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.dietCokeCharcoal)
                Text(RegularCokeShame.verdict(for: item.id))
                    .font(.caption)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
        .padding(12)
        .background(BeverageBrand.regularCoke.lightColor, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private var userInfoRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                navigateToProfile()
            } label: {
                HStack(spacing: 12) {
                    avatarView
                    userDetails
                }
            }
            .buttonStyle(.plain)

            Spacer()
            ReactionButton(activity: item, large: true)
        }
    }

    private var avatarView: some View {
        AvatarView(
            displayName: item.displayName,
            profilePhotoID: userProfile?.profilePhotoID ?? item.profilePhotoID,
            profileEmoji: userProfile?.profileEmoji ?? item.profileEmoji,
            size: 44
        )
        .task {
            if userProfile == nil {
                userProfile = try? await friendService.lookupUserByID(item.userID)
            }
        }
    }

    private var userDetails: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(item.displayName)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(.dietCokeCharcoal)

                if item.isPremium {
                    proBadge
                }

                if isLoadingProfile {
                    ProgressView()
                        .scaleEffect(0.6)
                }
            }

            HStack(spacing: 6) {
                if let drinkType = item.payload.drinkType {
                    if let ounces = item.payload.drinkOunces, ounces != drinkType.ounces {
                        Text("\(drinkType.displayName) · \(Volume.drink(ounces))")
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)
                    } else {
                        Text(drinkType.displayName)
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)
                    }
                }

                Text("·")
                    .foregroundColor(.dietCokeDarkSilver)

                Text(item.formattedTime)
                    .font(.caption)
                    .foregroundColor(.dietCokeDarkSilver)
            }
        }
    }

    private var proBadge: some View {
        HStack(spacing: 2) {
            Image(systemName: "crown.fill")
                .font(.system(size: 8))
            Text("PRO")
                .font(.system(size: 9, weight: .bold))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 1.0, green: 0.84, blue: 0.0),
                    Color(red: 0.9, green: 0.7, blue: 0.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(Capsule())
    }

    @ViewBuilder
    private var drinkDetailsView: some View {
        let hasDetails = item.payload.drinkRating != nil
            || item.payload.drinkOunces != nil
            || item.payload.drinkSpecialEdition != nil
            || item.payload.drinkStateCode != nil
            || (item.payload.drinkBrand != nil && item.payload.drinkBrand != .dietCoke)

        if hasDetails {
            // Scrolls sideways on narrow phones instead of squeezing pills into 3 lines.
            ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Rating
                if let rating = item.payload.drinkRating {
                    HStack(spacing: 4) {
                        Image(systemName: rating.icon)
                            .font(.system(size: 12))
                            .foregroundColor(rating.color)
                        Text(rating.displayName)
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.dietCokeCharcoal)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(rating.color.opacity(0.12))
                    )
                }

                // Ounces
                if let ounces = item.payload.drinkOunces {
                    HStack(spacing: 4) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.blue)
                        Text(Volume.drink(ounces))
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.dietCokeCharcoal)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(Color.blue.opacity(0.1))
                    )
                }

                // Special Edition
                if let edition = item.payload.drinkSpecialEdition {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkle")
                            .font(.system(size: 10))
                            .foregroundColor(.yellow)
                        Text(SpecialEdition(rawValue: edition)?.displayName ?? edition)
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.dietCokeCharcoal)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(Color.yellow.opacity(0.12))
                    )
                }

                // State (America 250 mini cans)
                if let code = item.payload.drinkStateCode, let can = StateCan.byCode[code] {
                    HStack(spacing: 4) {
                        Image(systemName: can.icon)
                            .font(.system(size: 10))
                            .foregroundColor(.dietCokeRed)
                        Text(can.name)
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.dietCokeCharcoal)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(Color.dietCokeRed.opacity(0.12))
                    )
                }

                // Brand (only show if not default Diet Coke)
                if let brand = item.payload.drinkBrand, brand != .dietCoke {
                    Text(brand.rawValue)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.dietCokeCharcoal)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(brand.color.opacity(0.12))
                        )
                }

            }
            .lineLimit(1)
            }
            .scrollClipDisabled()
        }
    }

    @ViewBuilder
    private var noteView: some View {
        if let note = item.payload.drinkNote, !note.isEmpty {
            Text("\"\(note)\"")
                .font(.body)
                .italic()
                .foregroundColor(.dietCokeCharcoal)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(noteBackground)
                )
        }
    }

    @ViewBuilder
    private var hintText: some View {
        if photo != nil {
            Text("Double-tap photo to cheers")
                .font(.caption2)
                .foregroundColor(.dietCokeDarkSilver.opacity(0.6))
        }
    }

    // MARK: - Actions

    private func doubleTapCheers() {
        guard !hasCheered else { return }
        HapticManager.cheerSent()

        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            showCheersAnimation = true
        }

        Task {
            await activityService.toggleCheers(for: item)
            try? await Task.sleep(for: .seconds(0.8))
            withAnimation(.easeOut(duration: 0.25)) {
                showCheersAnimation = false
            }
        }
    }

    private func navigateToProfile() {
        guard !isLoadingProfile else { return }
        if let profile = userProfile {
            navigationPath.append(profile)
            return
        }
        isLoadingProfile = true
        Task {
            do {
                if let profile = try await friendService.lookupUserByID(item.userID) {
                    userProfile = profile
                    navigationPath.append(profile)
                }
            } catch {
                AppLogger.friends.error("Failed to load profile: \(error.localizedDescription)")
            }
            isLoadingProfile = false
        }
    }

    private func blockUser() async {
        guard let currentUserID = identityService.currentIdentity?.userIDString else { return }
        do {
            try await friendService.blockUser(blockerID: currentUserID, targetID: item.userID)
            globalFeedService.removeItemsFromUser(item.userID)
            hasBlocked = true
            dismiss()
        } catch {
            AppLogger.friends.error("Failed to block user: \(error.localizedDescription)")
        }
    }
}

#if DEBUG
#Preview {
    GlobalFeedDetailView(item: PreviewSamples.sampleActivity(), photo: nil)
        .withPreviewEnvironment()
}
#endif
