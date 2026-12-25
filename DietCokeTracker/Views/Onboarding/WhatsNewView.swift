import SwiftUI

struct WhatsNewView: View {
    @EnvironmentObject var preferences: UserPreferences
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var releases: [WhatsNewRelease] {
        WhatsNewRelease.allReleases
    }

    private var latestVersion: String? {
        releases.first?.version
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 32) {
                    VStack(spacing: 8) {
                        Text("What's New")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(.dietCokeCharcoal)

                        if let latest = latestVersion {
                            Text("Latest: v\(latest)")
                                .font(.subheadline)
                                .foregroundColor(.dietCokeDarkSilver)
                        }
                    }
                    .padding(.top, 20)

                    VStack(spacing: 28) {
                        ForEach(releases) { release in
                            WhatsNewReleaseSection(
                                release: release,
                                isLatest: release.version == latestVersion
                            )
                        }
                    }
                    .padding(.horizontal)

                    Spacer(minLength: 40)
                }
            }
            .background(
                (colorScheme == .dark
                    ? Color(red: 0.08, green: 0.08, blue: 0.10)
                    : Color(red: 0.96, green: 0.96, blue: 0.97))
                    .ignoresSafeArea()
            )
            .safeAreaInset(edge: .bottom) {
                Button {
                    preferences.markVersionSeen()
                    dismiss()
                } label: {
                    Text("Continue")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(
                                colors: [Color.dietCokeRed, Color.dietCokeDeepRed],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(Capsule())
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
                .background(
                    (colorScheme == .dark
                        ? Color(red: 0.08, green: 0.08, blue: 0.10)
                        : Color(red: 0.96, green: 0.96, blue: 0.97))
                )
            }
        }
    }
}

// MARK: - Release Model

struct WhatsNewRelease: Identifiable {
    let id: String
    let version: String
    let features: [WhatsNewFeature]

    init(version: String, features: [WhatsNewFeature]) {
        self.id = version
        self.version = version
        self.features = features
    }

    /// Releases in reverse chronological order — newest first.
    static let allReleases: [WhatsNewRelease] = [
        WhatsNewRelease(version: "2.6.1", features: [
            WhatsNewFeature(
                icon: "eyes",
                iconColor: .gray,
                title: "Regular Coke. Really?",
                description: "You asked for it. We have concerns. Log one if you must: it never counts toward your stats or streak, and you can confess to the Global feed."
            ),
            WhatsNewFeature(
                icon: "globe",
                iconColor: .red,
                title: "Global, Front and Center",
                description: "The latest photos from everyone on FridgeCig are now big on Today, with your friends right below. Photos from people on Android show up too."
            ),
            WhatsNewFeature(
                icon: "bell.badge.fill",
                iconColor: .pink,
                title: "Better Notifications",
                description: "See when each reaction came in and which photo it was for. Tap one to open the post."
            ),
            WhatsNewFeature(
                icon: "fork.knife",
                iconColor: .orange,
                title: "Guide on Today",
                description: "Turn on location and Today tells you if the restaurant you're in pours real Diet Coke."
            )
        ]),
        WhatsNewRelease(version: "2.6.0", features: [
            WhatsNewFeature(
                icon: "fork.knife",
                iconColor: .red,
                title: "Restaurant Guide",
                description: "See which spots near you pour real Diet Coke, and confirm it with one tap. Find it under More, or on Today when you're at one."
            ),
            WhatsNewFeature(
                icon: "bell.badge.fill",
                iconColor: .pink,
                title: "Reactions & Notifications",
                description: "Tap the clap on any post to react with 👏 🔥 😍 😂 🥤. The new bell in Social shows who reacted to your posts, and invites are easier to send."
            ),
            WhatsNewFeature(
                icon: "person.2.fill",
                iconColor: .green,
                title: "Android Beta",
                description: "FridgeCig is coming to Android, starting with a beta. Friends on it can add you with your friend code and show up in your friends, feed and leaderboard."
            ),
            WhatsNewFeature(
                icon: "cup.and.saucer.fill",
                iconColor: .orange,
                title: "7-Eleven & Sonic Sizes",
                description: "Big Gulp, Super Big Gulp, Double Gulp and every Sonic size up to the Route 44."
            ),
            WhatsNewFeature(
                icon: "crown.fill",
                iconColor: .yellow,
                title: "More in Pro",
                description: "Track what your habit costs, dig into deeper stats, get monthly recaps and pick a new app icon."
            )
        ]),
        WhatsNewRelease(version: "2.5.3", features: [
            WhatsNewFeature(
                icon: "square.and.arrow.down.fill",
                iconColor: .red,
                title: "Bring Your Whole Year",
                description: "Tracked before FridgeCig? Add your monthly totals from the link under the Wrapped card and they'll show up in your 2026 Wrapped."
            ),
            WhatsNewFeature(
                icon: "bolt.fill",
                iconColor: .orange,
                title: "Catch Up Faster",
                description: "Log several drinks back to back. No more waiting between each one."
            ),
            WhatsNewFeature(
                icon: "clock.fill",
                iconColor: .blue,
                title: "Pick the Time",
                description: "Had it earlier? Tap When on the add screen to set the day and time, up to a week back."
            ),
            WhatsNewFeature(
                icon: "wrench.and.screwdriver.fill",
                iconColor: .gray,
                title: "Fixes",
                description: "Deleting your account works again, and profile setup now helps you sign in to iCloud so friends can find you."
            )
        ]),
        WhatsNewRelease(version: "2.5.2", features: [
            WhatsNewFeature(
                icon: "gift.fill",
                iconColor: .red,
                title: "FridgeCig Wrapped 2026",
                description: "Your year in Diet Coke: your total, longest streak, peak hour and sipper type. Tap the red card on Home, open through January 31."
            ),
            WhatsNewFeature(
                icon: "lock.open.fill",
                iconColor: .pink,
                title: "New Here? Unlock Yours",
                description: "Log 10 drinks this December and your Wrapped unlocks. Home shows your progress."
            ),
            WhatsNewFeature(
                icon: "drop.fill",
                iconColor: .teal,
                title: "Metric Units",
                description: "See your drinks in milliliters and liters. It follows your region automatically, or pick a unit in Settings."
            ),
            WhatsNewFeature(
                icon: "square.and.arrow.up",
                iconColor: .blue,
                title: "Share Any Day",
                description: "Tap Past days on Home, then swipe or long-press any drink to share it."
            ),
            WhatsNewFeature(
                icon: "chart.bar.fill",
                iconColor: .purple,
                title: "Stats in the Tab Bar",
                description: "Stats moved into the tab bar. Cans now live under More."
            )
        ]),
        WhatsNewRelease(version: "2.5.0", features: [
            WhatsNewFeature(
                icon: "camera.fill",
                iconColor: .red,
                title: "Snap Your Drink",
                description: "Logging now starts with a photo. Your usual drink is ready to go, and extras like size and notes are tucked under More Details."
            ),
            WhatsNewFeature(
                icon: "globe",
                iconColor: .green,
                title: "Post to Global",
                description: "Share your drink photo with the whole community in one tap. You choose Global, Friends, or Only Me every time."
            ),
            WhatsNewFeature(
                icon: "flame.fill",
                iconColor: .orange,
                title: "Smarter Streak Reminders",
                description: "Reminders now know your streak and only nudge you on days you haven't logged."
            ),
            WhatsNewFeature(
                icon: "snowflake",
                iconColor: .cyan,
                title: "Holiday Creamy Vanilla",
                description: "This season's Coke Zero Sugar Holiday Creamy Vanilla is now a special edition you can log and collect, plus Orange Cream."
            )
        ]),
        WhatsNewRelease(version: "2.2.0", features: [
            WhatsNewFeature(
                icon: "bell.badge.fill",
                iconColor: .orange,
                title: "Today's Recap",
                description: "Get an end-of-day notification with your drinks, ounces, and streak — and see how you stacked up against yesterday."
            ),
            WhatsNewFeature(
                icon: "applewatch",
                iconColor: .blue,
                title: "Better Apple Watch Sync",
                description: "Drinks you log on your phone now show up on your Watch faster and stay reliably in sync."
            ),
            WhatsNewFeature(
                icon: "bolt.fill",
                iconColor: .yellow,
                title: "Faster & Smoother",
                description: "Snappier logging, cleaner animations, and a batch of bug fixes throughout the app."
            )
        ]),
        WhatsNewRelease(version: "2.0", features: [
            WhatsNewFeature(
                icon: "rectangle.stack.fill",
                iconColor: .dietCokeRed,
                title: "Unified Feed",
                description: "Friends and Global feeds combined into one tab with a simple toggle."
            ),
            WhatsNewFeature(
                icon: "eye.fill",
                iconColor: .blue,
                title: "Post Visibility",
                description: "Choose who sees each drink: Only Me, Friends, or Public."
            ),
            WhatsNewFeature(
                icon: "person.crop.circle.fill",
                iconColor: .purple,
                title: "Profile Photos & Emoji",
                description: "Set a profile photo or pick an emoji avatar to show up in feeds and leaderboards."
            ),
            WhatsNewFeature(
                icon: "person.badge.plus",
                iconColor: .green,
                title: "Tap to Add Friends",
                description: "Tap any username in the feed or leaderboard to view their profile and send a friend request."
            ),
            WhatsNewFeature(
                icon: "medal.fill",
                iconColor: .yellow,
                title: "Friend Badges",
                description: "View your friends' earned badges on their profile."
            ),
            WhatsNewFeature(
                icon: "snowflake",
                iconColor: .cyan,
                title: "Streak Freezes Fixed",
                description: "Pro subscribers get 3 freezes monthly. They auto-activate when you miss a day."
            ),
            WhatsNewFeature(
                icon: "widget.small.badge.plus",
                iconColor: .pink,
                title: "Social Widgets",
                description: "Medium and large widgets now show your top friend's streak alongside your stats."
            )
        ]),
        WhatsNewRelease(version: "1.2", features: [
            WhatsNewFeature(
                icon: "globe",
                iconColor: .green,
                title: "Global Explore Feed",
                description: "Share your drink photos with the community and see what others are sipping."
            ),
            WhatsNewFeature(
                icon: "hand.thumbsup.fill",
                iconColor: .orange,
                title: "Cheers",
                description: "Double-tap photos in the Global feed to send cheers to fellow fans."
            )
        ]),
        WhatsNewRelease(version: "1.1", features: [
            WhatsNewFeature(
                icon: "face.smiling.fill",
                iconColor: .pink,
                title: "Fun Achievements",
                description: "40+ new hilarious badges to unlock and share with friends."
            ),
            WhatsNewFeature(
                icon: "leaf.fill",
                iconColor: .yellow,
                title: "Caffeine Free Options",
                description: "Track DC Caffeine Free and Coke Zero Caffeine Free."
            ),
            WhatsNewFeature(
                icon: "bell.badge.fill",
                iconColor: .orange,
                title: "Smart Notifications",
                description: "Streak reminders and friend activity alerts."
            ),
            WhatsNewFeature(
                icon: "square.and.arrow.up",
                iconColor: .blue,
                title: "Export Your Data",
                description: "Download your complete drink history anytime."
            )
        ]),
        WhatsNewRelease(version: "1.0", features: [
            WhatsNewFeature(
                icon: "sparkles",
                iconColor: .dietCokeRed,
                title: "Welcome to FridgeCig!",
                description: "Track your DC consumption, earn badges, and compete with friends."
            )
        ])
    ]
}

// MARK: - Feature Model

struct WhatsNewFeature: Identifiable {
    let id = UUID()
    let icon: String
    let iconColor: Color
    let title: String
    let description: String
}

// MARK: - Release Section

private struct WhatsNewReleaseSection: View {
    let release: WhatsNewRelease
    let isLatest: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Version \(release.version)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .tracking(0.5)
                    .foregroundColor(.dietCokeCharcoal)

                if isLatest {
                    Text("LATEST")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.dietCokeRed)
                        .clipShape(Capsule())
                }

                Spacer()
            }
            .padding(.leading, 4)

            VStack(spacing: 12) {
                ForEach(release.features) { feature in
                    WhatsNewFeatureRow(feature: feature)
                }
            }
        }
    }
}

// MARK: - Feature Row

private struct WhatsNewFeatureRow: View {
    let feature: WhatsNewFeature
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        LinearGradient(
                            colors: [feature.iconColor.opacity(0.2), feature.iconColor.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 56, height: 56)

                Image(systemName: feature.icon)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(feature.iconColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(feature.title)
                    .font(.headline)
                    .foregroundColor(.dietCokeCharcoal)

                Text(feature.description)
                    .font(.subheadline)
                    .foregroundColor(.dietCokeDarkSilver)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(colorScheme == .dark ? Color(white: 0.12) : Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.dietCokeSilver.opacity(0.15), lineWidth: 1)
        )
    }
}

#if DEBUG
#Preview {
    WhatsNewView().withPreviewEnvironment()
}
#endif
