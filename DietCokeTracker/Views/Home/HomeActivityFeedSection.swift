import SwiftUI
import UIKit

struct HomeActivityFeedSection: View {
    @EnvironmentObject var activityService: ActivityFeedService
    @EnvironmentObject var identityService: IdentityService
    @EnvironmentObject var friendService: FriendConnectionService
    @EnvironmentObject var globalFeedService: GlobalFeedService
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var communityPhotos: [String: UIImage] = [:]
    /// What was last on screen, kept up while a refresh empties the service's list.
    @State private var lastCommunityItems: [ActivityItem] = []
    @State private var selectedItem: ActivityItem?

    /// One big photo plus a 2x2 grid.
    private static let communityLimit = 5

    private var communityItems: [ActivityItem] {
        let latest = Array(globalFeedService.items.prefix(Self.communityLimit))
        return latest.isEmpty && globalFeedService.isLoading ? lastCommunityItems : latest
    }

    /// Everyone sees the Global feed first; friends' activity (if any) is a short list under it.
    private var showsCommunity: Bool {
        !communityItems.isEmpty || globalFeedService.isLoading
    }

    private var hasFriends: Bool { !friendService.friends.isEmpty }

    private var recentActivities: [ActivityItem] {
        Array(activityService.activities.prefix(showsCommunity ? 2 : 5))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showsCommunity {
                sectionHeader("FROM THE COMMUNITY", showsSeeAll: true) {
                    GlobalFeedView(source: "today")
                        .navigationTitle("Global Feed")
                        .navigationBarTitleDisplayMode(.inline)
                }
                communitySection
            }

            // Friendless users who can see the community don't need the "add friends" empty state too.
            if hasFriends || !showsCommunity {
                if showsCommunity { Divider() }
                sectionHeader(showsCommunity ? "FRIENDS" : "ACTIVITY",
                              showsSeeAll: !activityService.activities.isEmpty) {
                    ActivityFeedView()
                }
                friendsSection
            }
        }
        .padding(20)
        .background(Color.dietCokeCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.3 : 0.06), radius: 12, x: 0, y: 4)
        .sheet(item: $selectedItem) { item in
            // The live item, so reactions stay current while it's open.
            GlobalFeedDetailView(
                item: globalFeedService.items.first(where: { $0.id == item.id }) ?? item,
                photo: item.payload.photoURL.flatMap { communityPhotos[$0] }
            )
        }
        .task(id: identityService.state) {
            guard identityService.state == .ready,
                  let userID = identityService.currentProfile?.userIDString else { return }
            let friendIDs = friendService.friends.map { $0.userIDString }
            activityService.configure(currentUserID: userID, friendIDs: friendIDs)
            globalFeedService.observeCheersUpdates(from: activityService)
            async let friends: Void = activityService.fetchActivities()
            async let community: Void = refreshCommunity(userID: userID)
            _ = await (friends, community)
        }
        .task(id: communityItems.map(\.id)) {
            // Keyed on the items so a freshly posted Global photo (inserted
            // locally) gets its picture too.
            let items = communityItems
            guard !items.isEmpty else { return }
            lastCommunityItems = items
            for item in items {
                guard let photoURL = item.payload.photoURL, communityPhotos[photoURL] == nil else { continue }
                if let image = await globalFeedService.fetchPhoto(recordName: photoURL) {
                    communityPhotos[photoURL] = image
                }
            }
        }
    }

    /// Blocked people have to be known before the feed loads, or their photos show up here.
    private func refreshCommunity(userID: String) async {
        if let blocked = try? await friendService.fetchBlockedUserIDs(forUserID: userID) {
            globalFeedService.configure(blockedUserIDs: blocked)
        }
        await globalFeedService.refresh()
    }

    private func sectionHeader<Destination: View>(
        _ title: String,
        showsSeeAll: Bool,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1.5)
                .foregroundColor(.dietCokeDarkSilver)

            Spacer()

            if showsSeeAll {
                NavigationLink(destination: destination) {
                    Text("See All")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.dietCokeRed)
                }
            }
        }
    }

    // MARK: - Community

    @ViewBuilder
    private var communitySection: some View {
        let items = communityItems
        VStack(alignment: .leading, spacing: 8) {
            if let hero = items.first {
                // Whole rows only, so the grid never ends on a gap.
                let rest = Array(items.dropFirst())
                let gridItems = Array(rest.prefix(rest.count - rest.count % 2))
                // Side by side on iPad, where a full-width square would fill the screen.
                let layout = sizeClass == .regular
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                    : AnyLayout(VStackLayout(spacing: 8))
                layout {
                    communityCell(for: hero, position: 0)
                        .frame(maxWidth: sizeClass == .regular ? 480 : .infinity)
                    if !gridItems.isEmpty {
                        communityGrid(gridItems)
                            .frame(maxWidth: sizeClass == .regular ? 480 : .infinity)
                    }
                }
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.dietCokeSilver.opacity(0.15))
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: sizeClass == .regular ? 480 : .infinity)
                    .overlay { ProgressView().tint(.dietCokeDarkSilver) }
            }

            Text("Log a drink with a photo to join them")
                .font(.system(size: 12))
                .foregroundColor(.dietCokeDarkSilver)
                .padding(.top, 4)
        }
    }

    private func communityGrid(_ items: [ActivityItem]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                communityCell(for: item, position: index + 1)
            }
        }
    }

    private func communityCell(for item: ActivityItem, position: Int) -> some View {
        let isHero = position == 0
        let shape = RoundedRectangle(cornerRadius: isHero ? 16 : 12)
        return Button {
            TelemetryService.globalPhotoOpened(source: "today", position: position)
            selectedItem = item
        } label: {
            Color.dietCokeSilver.opacity(0.15)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let photoURL = item.payload.photoURL, let image = communityPhotos[photoURL] {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ProgressView().tint(.dietCokeDarkSilver)
                    }
                }
                .overlay {
                    LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                }
                .overlay(alignment: .topLeading) {
                    if item.isStray { StrayedBadge() }
                }
                .overlay(alignment: .bottom) {
                    cellCaption(for: item, isHero: isHero)
                }
                .clipShape(shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(for: item))
        .accessibilityAddTraits(.isButton)
    }

    private func cellCaption(for item: ActivityItem, isHero: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.system(size: isHero ? 17 : 12, weight: .semibold))
                if isHero {
                    Text([item.payload.drinkType?.displayName, item.formattedTime]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 13))
                        .opacity(0.9)
                }
            }
            Spacer(minLength: 0)
            if item.cheersCount > 0 {
                Text("\(item.topReactions.prefix(isHero ? 3 : 1).map(\.emoji).joined()) \(item.cheersCount)")
                    .font(.system(size: isHero ? 15 : 11, weight: .semibold))
                    .layoutPriority(1)
            }
        }
        .lineLimit(1)
        .foregroundColor(.white)
        .padding(isHero ? 14 : 8)
    }

    private func accessibilityText(for item: ActivityItem) -> String {
        var parts = ["Photo from \(item.displayName)"]
        if let drink = item.payload.drinkType?.displayName { parts.append(drink) }
        if item.isStray { parts.append("Regular Coke") }
        parts.append(item.formattedTime)
        if item.cheersCount > 0 {
            parts.append(item.cheersCount == 1 ? "1 reaction" : "\(item.cheersCount) reactions")
        }
        return parts.joined(separator: ", ")
    }

    // MARK: - Friends

    @ViewBuilder
    private var friendsSection: some View {
        if !recentActivities.isEmpty {
            VStack(spacing: 12) {
                ForEach(recentActivities) { activity in
                    NavigationLink {
                        ActivityFeedView()
                    } label: {
                        friendRow(activity)
                    }
                    .buttonStyle(.plain)
                }
            }
        } else if activityService.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        } else if showsCommunity {
            Text("Nothing new from your friends yet")
                .font(.system(size: 13))
                .foregroundColor(.dietCokeDarkSilver)
        } else {
            emptyState
        }
    }

    private func friendRow(_ activity: ActivityItem) -> some View {
        HStack(spacing: 10) {
            AvatarView(
                displayName: activity.displayName,
                profilePhotoID: activity.profilePhotoID,
                profileEmoji: activity.profileEmoji,
                size: 32
            )
            Text(activity.title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.dietCokeCharcoal)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(activity.formattedTime)
                .font(.system(size: 12))
                .foregroundColor(.dietCokeDarkSilver)
                .lineLimit(1)
                .layoutPriority(1)
        }
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.dietCokeSilver.opacity(0.1))
                    .frame(width: 60, height: 60)

                Image(systemName: "person.2.wave.2")
                    .font(.system(size: 24))
                    .foregroundColor(.dietCokeDarkSilver)
            }

            VStack(spacing: 4) {
                Text("No activity yet")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.dietCokeCharcoal)
                Text("Add friends to see their activity here")
                    .font(.system(size: 12))
                    .foregroundColor(.dietCokeDarkSilver)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        HomeActivityFeedSection()
            .padding()
    }
    .withPreviewEnvironment()
}
#endif
