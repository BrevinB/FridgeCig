import Foundation
import Combine

/// "Who reacted to my posts" plus friend requests, with an unread count for the bell.
///
/// Built from what the feed already loads (your own posts are in the friends feed), so it
/// costs no extra CloudKit queries. CloudKit doesn't record when someone reacted, so the
/// first time a reaction is seen counts as its time; Android reactions come with a real one.
@MainActor
final class InboxService: ObservableObject {
    static let shared = InboxService()

    struct Item: Identifiable, Equatable {
        enum Kind: Equatable {
            case reaction(Reaction, activityID: UUID, postTitle: String)
            case friendRequest
        }
        let id: String
        let kind: Kind
        let userID: String
        let date: Date
        var isUnread: Bool
    }

    @Published private(set) var items: [Item] = []
    var unreadCount: Int { items.filter(\.isUnread).count }

    private let defaults = UserDefaults.standard
    private enum Key {
        static let firstSeen = "inbox.firstSeen"
        static let seen = "inbox.seen"
        static let primed = "inbox.primed"
    }
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    /// Rebuild whenever the feed or friend requests change.
    func observe(activityService: ActivityFeedService, friendService: FriendConnectionService) {
        cancellables.removeAll()
        Publishers.CombineLatest3(
            activityService.$activities,
            activityService.$androidReactionsOnMine,
            friendService.$pendingRequests
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self, weak activityService] activities, android, requests in
            guard let self, let me = activityService?.myUserID else { return }
            self.rebuild(me: me, activities: activities, android: android, requests: requests)
        }
        .store(in: &cancellables)
    }

    func markAllRead() {
        var seen = Set(defaults.stringArray(forKey: Key.seen) ?? [])
        seen.formUnion(items.map(\.id))
        defaults.set(Array(seen.suffix(1000)), forKey: Key.seen)
        items = items.map { var i = $0; i.isUnread = false; return i }
    }

    func clear() {
        [Key.firstSeen, Key.seen, Key.primed].forEach(defaults.removeObject(forKey:))
        items = []
    }

    private func rebuild(
        me: String,
        activities: [ActivityItem],
        android: [UUID: [SocialBridge.BridgedReaction]],
        requests: [FriendConnection]
    ) {
        var firstSeen = defaults.dictionary(forKey: Key.firstSeen) as? [String: Double] ?? [:]
        let seen = Set(defaults.stringArray(forKey: Key.seen) ?? [])
        // The first time this runs, everything already there is old news, not 40 unread.
        let primed = defaults.bool(forKey: Key.primed)
        let now = Date()
        var built: [Item] = []

        for post in activities where post.userID == me && !post.isLocalOnly {
            let androidDates = Dictionary(
                (android[post.id] ?? []).compactMap { r in r.date.map { (r.userID, $0) } },
                uniquingKeysWith: { a, _ in a }
            )
            for (userID, reaction) in post.reactions where userID != me {
                let id = "\(post.id.uuidString)|\(userID)|\(reaction.rawValue)"
                let date: Date
                if let d = androidDates[userID] {
                    date = d
                } else if let t = firstSeen[id] {
                    date = Date(timeIntervalSince1970: t)
                } else {
                    date = primed ? now : post.timestamp
                    firstSeen[id] = date.timeIntervalSince1970
                }
                built.append(Item(
                    id: id,
                    kind: .reaction(reaction, activityID: post.id, postTitle: Self.postTitle(post)),
                    userID: userID,
                    date: date,
                    isUnread: primed && !seen.contains(id)
                ))
            }
        }
        for request in requests where request.targetID == me {
            let id = "request|\(request.id.uuidString)"
            built.append(Item(
                id: id, kind: .friendRequest, userID: request.requesterID,
                date: request.createdAt, isUnread: !seen.contains(id)
            ))
        }

        // Keep the stored dates for things still around.
        let live = Set(built.map(\.id))
        firstSeen = firstSeen.filter { live.contains($0.key) }
        defaults.set(firstSeen, forKey: Key.firstSeen)
        if !primed && !activities.isEmpty { defaults.set(true, forKey: Key.primed) }

        items = built.sorted { $0.date > $1.date }
    }

    /// "your 20oz Bottle", "your Streak Master badge", "your 30-day streak".
    static func postTitle(_ post: ActivityItem) -> String {
        switch post.type {
        case .drinkLog:
            return post.payload.drinkType.map { "your \($0.displayName)" } ?? "your drink"
        case .badgeUnlock:
            return post.payload.badgeTitle.map { "your \($0) badge" } ?? "your badge"
        case .streakMilestone:
            return post.payload.streakDays.map { "your \($0)-day streak" } ?? "your streak"
        }
    }
}
