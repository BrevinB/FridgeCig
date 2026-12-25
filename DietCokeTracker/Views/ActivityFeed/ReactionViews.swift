import SwiftUI

// MARK: - People names

/// Names and avatars for whoever reacted: friends first, then Android friends, then a
/// one-time CloudKit lookup (people reacting to Global photos can be strangers).
@MainActor
final class PeopleDirectory: ObservableObject {
    static let shared = PeopleDirectory()
    struct Person { let name: String; let emoji: String?; let photoID: String? }

    @Published private var looked: [String: Person] = [:]
    private var inFlight = Set<String>()

    func person(_ userID: String, friends: FriendConnectionService) -> Person? {
        #if DEBUG
        // Settings → Debug → fake friends & feed.
        let fake = ["test1": "DCFan", "test2": "CokeZeroKing", "test3": "FountainFinder", "test4": "SodaQueen", "test5": "BubbleMaster"]
        if let name = fake[userID] { return Person(name: name, emoji: nil, photoID: nil) }
        #endif
        if let f = friends.friends.first(where: { $0.userIDString == userID }) {
            return Person(name: f.displayName, emoji: f.profileEmoji, photoID: f.profilePhotoID)
        }
        if let p = SocialBridge.shared.person(userID) {
            return Person(name: p.displayName, emoji: p.profileEmoji, photoID: nil)
        }
        if let p = looked[userID] { return p }
        if !inFlight.contains(userID) {
            inFlight.insert(userID)
            Task {
                if let p = try? await friends.lookupUserByID(userID) {
                    looked[userID] = Person(name: p.displayName, emoji: p.profileEmoji, photoID: p.profilePhotoID)
                }
            }
        }
        return nil
    }
}

// MARK: - Reaction button

/// Tap: a strip of 👏 🔥 😍 😂 🥤 to pick from (tap yours again to take it back).
/// On your own post it shows who reacted instead.
struct ReactionButton: View {
    let activity: ActivityItem
    var large = false
    @EnvironmentObject var activityService: ActivityFeedService
    @State private var bounce = false
    @State private var showingWho = false
    @State private var picking = false

    private var live: ActivityItem {
        activityService.activities.first(where: { $0.id == activity.id }) ?? activity
    }
    private var isMine: Bool { activity.userID == activityService.myUserID }
    private var mine: Reaction? { activityService.myReaction(on: activity) }

    var body: some View {
        let item = live
        Button {
            if isMine {
                if item.cheersCount > 0 { showingWho = true }
                return
            }
            picking = true
        } label: {
            HStack(spacing: 5) {
                if let mine {
                    Text(mine.emoji).font(.system(size: large ? 18 : 15))
                } else if isMine && item.cheersCount > 0 {
                    Text(item.topReactions.prefix(3).map(\.emoji).joined())
                        .font(.system(size: large ? 16 : 13))
                } else {
                    Image(systemName: "hands.clap")
                        .font(large ? .system(size: 18) : .body)
                }
                if item.cheersCount > 0 {
                    if !isMine, item.topReactions.contains(where: { $0 != mine }) {
                        Text(item.topReactions.filter { $0 != mine }.prefix(2).map(\.emoji).joined())
                            .font(.system(size: large ? 13 : 11))
                    }
                    Text("\(item.cheersCount)")
                        .font(large ? .subheadline : .caption)
                        .fontWeight(.semibold)
                }
            }
            .symbolEffect(.bounce, value: bounce)
            .scaleEffect(bounce ? 1.12 : 1)
            .foregroundColor(mine != nil ? .orange : .dietCokeDarkSilver)
            .padding(.horizontal, large ? 14 : 12)
            .padding(.vertical, large ? 10 : 8)
            .background(
                Capsule().fill(mine != nil ? Color.orange.opacity(0.15) : Color(.systemGray6))
            )
        }
        .buttonStyle(.plain)
        .popover(isPresented: $picking, arrowEdge: .bottom) {
            ReactionPicker(current: mine, showWho: item.cheersCount > 0) { choice in
                picking = false
                switch choice {
                case .react(let r): react(r == mine ? nil : r)
                case .who: showingWho = true
                }
            }
            .presentationCompactAdaptation(.popover)
        }
        .accessibilityLabel(mine.map { "Reacted \($0.label)" } ?? "React")
        .accessibilityHint(isMine ? "Shows who reacted" : "Choose a reaction")
        .sheet(isPresented: $showingWho) {
            ReactionsListSheet(activity: item)
                .presentationDetents([.medium, .large])
        }
    }

    private func react(_ reaction: Reaction?) {
        HapticManager.cheerSent()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { bounce = true }
        Task {
            await activityService.setReaction(reaction, on: activity)
            withAnimation(.easeOut(duration: 0.2)) { bounce = false }
        }
    }
}

// MARK: - Picker

/// The strip of reactions that pops up from the button.
struct ReactionPicker: View {
    enum Choice { case react(Reaction), who }
    let current: Reaction?
    let showWho: Bool
    let onPick: (Choice) -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(Reaction.allCases) { r in
                    Button { onPick(.react(r)) } label: {
                        VStack(spacing: 3) {
                            Text(r.emoji)
                                .font(.system(size: 30))
                                .scaleEffect(r == current ? 1.1 : 1)
                            Text(r.label)
                                .font(.caption2.weight(r == current ? .bold : .medium))
                                .foregroundColor(r == current ? .orange : .secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(width: 58, height: 62)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(r == current ? Color.orange.opacity(0.18) : .clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(r == current ? "\(r.label), selected. Tap to remove" : r.label)
                }
            }
            if current != nil || showWho {
                HStack(spacing: 16) {
                    if current != nil {
                        Text("Tap yours again to remove").font(.caption2).foregroundColor(.secondary)
                    }
                    if showWho {
                        Button("See who reacted") { onPick(.who) }.font(.caption.weight(.semibold))
                    }
                }
            }
        }
        .padding(10)
    }
}

// MARK: - Who reacted

struct ReactionsListSheet: View {
    let activity: ActivityItem
    @EnvironmentObject var friendService: FriendConnectionService
    @ObservedObject private var people = PeopleDirectory.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let rows = activity.reactions.sorted { $0.value.rawValue < $1.value.rawValue }
        NavigationStack {
            List {
                if !activity.topReactions.isEmpty {
                    Section {
                        HStack(spacing: 14) {
                            ForEach(activity.topReactions) { r in
                                let n = activity.reactions.values.filter { $0 == r }.count
                                Text("\(r.emoji) \(n)").font(.headline)
                            }
                        }
                    }
                }
                Section {
                    ForEach(rows, id: \.key) { userID, reaction in
                        let p = people.person(userID, friends: friendService)
                        HStack(spacing: 12) {
                            AvatarView(displayName: p?.name ?? "?", profilePhotoID: p?.photoID, profileEmoji: p?.emoji, size: 36)
                            Text(p?.name ?? "FridgeCig user").fontWeight(.medium)
                            Spacer()
                            Text(reaction.emoji).font(.title3)
                        }
                    }
                }
            }
            .navigationTitle("Reactions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
