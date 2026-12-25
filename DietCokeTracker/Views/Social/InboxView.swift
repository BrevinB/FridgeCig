import SwiftUI

/// The bell in Social: reactions on your posts and friend requests, newest first.
struct InboxView: View {
    var onOpenFriends: () -> Void = {}
    @ObservedObject private var inbox = InboxService.shared
    @ObservedObject private var people = PeopleDirectory.shared
    @EnvironmentObject var friendService: FriendConnectionService
    @EnvironmentObject var activityService: ActivityFeedService
    @Environment(\.dismiss) private var dismiss
    @State private var openedPost: ActivityItem?

    var body: some View {
        NavigationStack {
            Group {
                if inbox.items.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing yet", systemImage: "bell")
                    } description: {
                        Text("When friends react to your posts or send you a request, it shows up here.")
                    }
                } else {
                    List {
                        let new = inbox.items.filter(\.isUnread)
                        let earlier = inbox.items.filter { !$0.isUnread }
                        if !new.isEmpty {
                            Section("New") { ForEach(new) { row($0) } }
                        }
                        if !earlier.isEmpty {
                            Section(new.isEmpty ? "" : "Earlier") { ForEach(earlier.prefix(100)) { row($0) } }
                        }
                    }
                }
            }
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $openedPost) { post in
                InboxPostSheet(post: post)
            }
        }
        .onAppear { TelemetryService.inboxOpened(unread: inbox.unreadCount) }
        // Seen once you've looked; the "New" section stays until you close it.
        .onDisappear { inbox.markAllRead() }
    }

    @ViewBuilder
    private func row(_ item: InboxService.Item) -> some View {
        let p = people.person(item.userID, friends: friendService)
        let name = p?.name ?? "Someone"
        Button {
            switch item.kind {
            case .friendRequest:
                dismiss()
                onOpenFriends()
            case .reaction(_, let activityID, _):
                openedPost = activityService.activities.first { $0.id == activityID }
            }
        } label: {
            HStack(spacing: 12) {
                ZStack(alignment: .bottomTrailing) {
                    AvatarView(displayName: name, profilePhotoID: p?.photoID, profileEmoji: p?.emoji, size: 42)
                    if case .reaction(let r, _, _) = item.kind {
                        Text(r.emoji)
                            .font(.system(size: 15))
                            .padding(2)
                            .background(Circle().fill(Color(.systemBackground)))
                            .offset(x: 4, y: 4)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    switch item.kind {
                    case .reaction(let r, _, let title):
                        (Text(name).bold() + Text(r == .cheers ? " cheered \(title)" : " reacted \(r.emoji) to \(title)"))
                            .foregroundColor(.primary)
                    case .friendRequest:
                        (Text(name).bold() + Text(" sent you a friend request"))
                            .foregroundColor(.primary)
                    }
                    Text(Self.ago(item.date))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
                if case .reaction(_, let activityID, _) = item.kind,
                   let photo = activityService.activities.first(where: { $0.id == activityID })?.payload.photoURL {
                    InboxThumbnail(photoRecordName: photo)
                }
                if item.isUnread {
                    Circle().fill(Color.dietCokeRed).frame(width: 8, height: 8)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private static let agoFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    private static func ago(_ date: Date) -> String {
        let now = Date()
        return now.timeIntervalSince(date) < 60 ? "Just now" : agoFormatter.localizedString(for: date, relativeTo: now)
    }
}

/// The photo someone reacted to, small, at the end of a row.
private struct InboxThumbnail: View {
    let photoRecordName: String
    @EnvironmentObject var activityService: ActivityFeedService
    @State private var image: UIImage?

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color.gray.opacity(0.15))
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
            .task(id: photoRecordName) { image = await activityService.fetchPhoto(recordName: photoRecordName) }
    }
}

/// The post behind a notification: photos open like they do in the Global feed, anything
/// else as its feed card. The reaction button on either shows who reacted.
private struct InboxPostSheet: View {
    let post: ActivityItem
    @EnvironmentObject var activityService: ActivityFeedService
    @Environment(\.dismiss) private var dismiss
    @State private var photo: UIImage?
    @State private var loaded = false

    var body: some View {
        if let reference = post.payload.photoURL {
            if loaded {
                GlobalFeedDetailView(item: post, photo: photo)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task {
                        photo = await activityService.fetchPhoto(recordName: reference)
                        loaded = true
                    }
            }
        } else {
            NavigationStack {
                ScrollView { ActivityItemRow(activity: post).padding() }
                    .navigationTitle("Your post")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                    .navigationDestination(for: UserProfile.self) { FriendDetailView(friend: $0) }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// Bell with an unread count, for the Social tab's toolbar.
struct InboxBellButton: View {
    @ObservedObject private var inbox = InboxService.shared
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: inbox.unreadCount > 0 ? "bell.badge.fill" : "bell")
                .symbolRenderingMode(.multicolor)
                .overlay(alignment: .topTrailing) {
                    if inbox.unreadCount > 0 {
                        Text(inbox.unreadCount > 9 ? "9+" : "\(inbox.unreadCount)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.dietCokeRed))
                            .offset(x: 10, y: -8)
                    }
                }
        }
        .accessibilityLabel(inbox.unreadCount > 0 ? "Notifications, \(inbox.unreadCount) new" : "Notifications")
    }
}
