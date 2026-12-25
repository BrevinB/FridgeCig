import Foundation
import Combine

/// "Who reacted to my posts" plus friend requests, with an unread count for the bell.
///
/// Built from what the feed already loads (your own posts are in the friends feed), so it
/// costs no extra CloudKit queries. Reactions from 2.6.1 on, and from Android, say when they
/// happened. For older ones the best guess is when the post was last saved, or when this
/// phone first saw the reaction, whichever is earlier.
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
            let reactions = post.reactions
            let exact = post.reactionTimes
            // People are listed in the order they reacted, so going newest first, nobody can
            // have reacted later than the one before them, or than the post's last save.
            var latest = min(now, post.modifiedAt ?? (primed ? now : post.timestamp))
            for userID in post.cheersUserIDs.reversed() where userID != me {
                guard let reaction = reactions[userID] else { continue }
                let id = "\(post.id.uuidString)|\(userID)|\(reaction.rawValue)"
                let date: Date
                if let d = androidDates[userID] {
                    date = d
                } else {
                    let known = exact[userID] ?? firstSeen[id].map(Date.init(timeIntervalSince1970:)) ?? latest
                    date = max(min(known, latest), post.timestamp)
                    firstSeen[id] = date.timeIntervalSince1970
                    latest = date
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

        // Forget reactions that were taken back, but only on posts that are loaded: the feed is
        // empty for a moment at every launch, and wiping then would re-date everything to now.
        let live = Set(built.map(\.id))
        let loaded = Set(activities.map(\.id.uuidString))
        firstSeen = firstSeen.filter { key, _ in
            live.contains(key) || !loaded.contains(String(key.prefix(36)))
        }
        if firstSeen.count > 1000 {
            let newest = firstSeen.sorted { $0.value > $1.value }.prefix(1000)
            firstSeen = Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })
        }
        defaults.set(firstSeen, forKey: Key.firstSeen)
        if !primed && !activities.isEmpty { defaults.set(true, forKey: Key.primed) }

        // Same time: keep the order they reacted in.
        items = built.enumerated()
            .sorted { ($0.element.date, $1.offset) > ($1.element.date, $0.offset) }
            .map(\.element)
    }

    /// "your 20oz Bottle", "your Streak Master badge", "your 30-day streak".
    static func postTitle(_ post: ActivityItem) -> String {
        switch post.type {
        case .drinkLog:
            return post.payload.drinkType.map { "your \($0.displayName)\(post.payload.photoURL == nil ? "" : " photo")" } ?? "your drink"
        case .badgeUnlock:
            return post.payload.badgeTitle.map { "your \($0) badge" } ?? "your badge"
        case .streakMilestone:
            return post.payload.streakDays.map { "your \($0)-day streak" } ?? "your streak"
        }
    }
}
