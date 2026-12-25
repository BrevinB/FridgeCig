//
//  BridgeSelfTest.swift
//  FridgeCig
//
//  DEBUG simulator only. Exercises SocialBridge against a local Supabase stack
//  without iCloud, printing FC-BRIDGE lines:
//
//      xcrun simctl launch --console-pty booted co.brevinb.fridgecig \
//          -supabaseURL http://127.0.0.1:54321 -supabaseKey <local key> \
//          -bridgeSelfTest <android friend code> [-bridgeStep request|check]
//

#if DEBUG && targetEnvironment(simulator)
import Foundation
import UIKit

@MainActor
enum BridgeSelfTest {
    private static var didRun = false

    static func runIfRequested() {
        guard !didRun else { return }
        didRun = true
        guard let code = UserDefaults.standard.string(forKey: "bridgeSelfTest") else { return }
        let step = UserDefaults.standard.string(forKey: "bridgeStep") ?? "request"
        Task { await run(androidCode: code, step: step) }
    }

    private static func log(_ s: String) { print("FC-BRIDGE: \(s)") }

    private static func run(androidCode: String, step: String) async {
        let bridge = SocialBridge.shared
        let legacy = "11111111-2222-3333-4444-555555555555"
        bridge.legacyUserID = legacy

        // This iPhone person's Supabase profile, as the mirror writes it.
        var me = UserProfile(from: UserIdentity(id: UUID(uuidString: legacy)!, displayName: "Bridge iPhone", friendCode: "IOSBRDG1"))
        me.weeklyDrinks = 5
        me.currentStreak = 3
        SupabaseService.shared.scheduleProfileMirror(me)
        try? await Task.sleep(nanoseconds: 3_500_000_000)

        switch step {
        case "global":
            // A Global photo from this iPhone, then everyone's from Supabase.
            let image = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 750)).image { ctx in
                UIColor.systemRed.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 600, height: 750))
                ("FROM IPHONE" as NSString).draw(at: CGPoint(x: 140, y: 340), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 48), .foregroundColor: UIColor.white])
            }
            let post = ActivityItem(
                id: UUID(uuidString: "6A0BA1A0-0000-4000-8000-000000000001")!,
                userID: legacy,
                displayName: "Bridge iPhone",
                type: .drinkLog,
                payload: .forDrink(type: .regularCan, note: "Global from iPhone", hasPhoto: true, photoURL: "CK-RECORD", entryID: "BRIDGE-GLOBAL-1", ounces: 12, brand: .dietCoke),
                isGlobalPhoto: true,
                visibility: .public
            )
            bridge.mirror(post, photo: image)
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            log("mirrored global photo \(post.id)")
            let global = await bridge.globalPhotos()
            log("android global photos: \(global.count) \(global.map(\.displayName))")
            if let first = global.first, let ref = first.payload.photoURL {
                let img = await bridge.photo(path: String(ref.dropFirst(SocialBridge.photoPrefix.count)))
                log("first android photo downloaded: \(img.map { "\(Int($0.size.width))x\(Int($0.size.height))" } ?? "nil")")
            }
        case "request":
            guard let android = await bridge.lookup(friendCode: androidCode) else { return log("lookup FAILED") }
            log("lookup ok: \(android.displayName) id=\(android.userIDString) weekly=\(android.weeklyDrinks)")
            do {
                try await bridge.sendRequest(to: android)
                log("request sent")
            } catch {
                log("request FAILED: \(error)")
            }
            let s = await bridge.load()
            log("after send: friends=\(s.friends.count) incoming=\(s.incoming.count) sent=\(s.sent.count) sentTo=\(s.sent.first?.targetID ?? "-") from=\(s.sent.first?.requesterID ?? "-")")
        default:
            let s = await bridge.load()
            log("friends=\(s.friends.map(\.displayName)) incoming=\(s.incoming.count) sent=\(s.sent.count)")
            let post = ActivityItem(
                id: UUID(uuidString: "ED4E8DA7-ED95-431A-A2D0-05E3FC341CF7")!,
                userID: legacy,
                displayName: "Bridge iPhone",
                type: .drinkLog,
                payload: .forDrink(type: .sevenElevenDoubleGulp, note: "from the iPhone", hasPhoto: false, photoURL: nil, entryID: "BRIDGE-ENTRY-1", rating: .crisp, ounces: 50, specialEdition: nil, brand: .dietCoke, stateCode: nil)
            )
            bridge.mirror(post)
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            log("mirrored post \(post.id)")
            let feed = await bridge.loadFeed(myActivityIDs: [post.id])
            for item in feed.items {
                log("feed: \(item.title) | \(item.subtitle ?? "-") | cheers=\(item.cheersCount) | \(item.timestamp)")
            }
            log("cheers on my post from Android: \(feed.cheersOnMine[post.id]?.count ?? 0), reactions: \(feed.reactionsOnMine[post.id]?.map(\.reaction.emoji) ?? [])")
            if let first = feed.items.first {
                await bridge.setReaction(activityID: first.id, reaction: .fire)
                let again = await bridge.loadFeed(myActivityIDs: [post.id])
                log("after cheering: cheers=\(again.items.first { $0.id == first.id }?.cheersCount ?? -1), includes me=\(again.items.first { $0.id == first.id }?.cheersUserIDs.contains(legacy) ?? false)")
            }
        }
        log("done")
    }
}
#endif
