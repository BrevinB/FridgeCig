package co.brevinb.fridgecig.social

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import java.time.Instant
import java.time.OffsetDateTime

/** `public.profiles`. `is_premium` and `legacy_cloudkit_user_id` are server-owned, so never sent. */
@Serializable
data class ProfileRow(
    val id: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("friend_code") val friendCode: String,
    @SerialName("is_public") val isPublic: Boolean = true,
    val platform: String = "android",
    @SerialName("current_streak") val currentStreak: Int = 0,
    @SerialName("weekly_drinks") val weeklyDrinks: Int = 0,
    @SerialName("weekly_ounces") val weeklyOunces: Double = 0.0,
    @SerialName("monthly_drinks") val monthlyDrinks: Int = 0,
    @SerialName("monthly_ounces") val monthlyOunces: Double = 0.0,
    @SerialName("all_time_drinks") val allTimeDrinks: Int = 0,
    @SerialName("all_time_ounces") val allTimeOunces: Double = 0.0,
    @SerialName("entry_count") val entryCount: Int = 0,
    @SerialName("average_ounces_per_entry") val averageOuncesPerEntry: Double = 0.0,
    @SerialName("stats_updated_at") val statsUpdatedAt: String = Instant.now().toString(),
    @SerialName("earned_badge_ids") val earnedBadgeIds: List<String> = emptyList(),
    @SerialName("profile_emoji") val profileEmoji: String? = null,
    @SerialName("share_photos_globally") val sharePhotosGlobally: Boolean = false,
    val username: String? = null,
    @SerialName("profile_photo_path") val profilePhotoPath: String? = null,
)

/** A profile as other people see it. */
@Serializable
data class PublicProfile(
    val id: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("friend_code") val friendCode: String,
    @SerialName("profile_emoji") val profileEmoji: String? = null,
    val platform: String = "ios",
    @SerialName("current_streak") val currentStreak: Int = 0,
    @SerialName("weekly_drinks") val weeklyDrinks: Int = 0,
    @SerialName("weekly_ounces") val weeklyOunces: Double = 0.0,
    @SerialName("monthly_drinks") val monthlyDrinks: Int = 0,
    @SerialName("monthly_ounces") val monthlyOunces: Double = 0.0,
    @SerialName("all_time_drinks") val allTimeDrinks: Int = 0,
    @SerialName("all_time_ounces") val allTimeOunces: Double = 0.0,
    @SerialName("earned_badge_ids") val earnedBadgeIds: List<String> = emptyList(),
    @SerialName("is_premium") val isPremium: Boolean = false,
    val username: String? = null,
    @SerialName("profile_photo_path") val profilePhotoPath: String? = null,
) {
    val isIPhone: Boolean get() = platform == "ios"
}

@Serializable
data class ConnectionRow(
    val id: String,
    @SerialName("requester_id") val requesterId: String,
    @SerialName("target_id") val targetId: String,
    val status: String,
    @SerialName("blocked_by") val blockedBy: String? = null,
    @SerialName("created_at") val createdAt: String,
)

@Serializable
data class NewConnection(
    @SerialName("requester_id") val requesterId: String,
    @SerialName("target_id") val targetId: String,
)

/** One place on a leaderboard. */
data class LeaderEntry(val profile: PublicProfile, val value: Double, val isMe: Boolean)

/** Someone this person blocked. Their profile is hidden from us, so the name is remembered locally. */
data class BlockedUser(val connectionId: String, val userId: String, val displayName: String)

@Serializable
data class ActivityAuthor(
    @SerialName("display_name") val displayName: String,
    @SerialName("profile_emoji") val profileEmoji: String? = null,
    @SerialName("profile_photo_path") val profilePhotoPath: String? = null,
    @SerialName("is_premium") val isPremium: Boolean = false,
)

@Serializable
data class ActivityRow(
    val id: String,
    @SerialName("user_id") val userId: String,
    val type: String,
    val visibility: String,
    val payload: JsonObject = JsonObject(emptyMap()),
    @SerialName("created_at") val createdAt: String,
    /** Embedded via the user_id foreign key; null if the author's profile isn't visible. */
    val profiles: ActivityAuthor? = null,
    @SerialName("photo_path") val photoPath: String? = null,
)

/** A row from `global_photos()`: a Global photo with its poster's name and emoji. */
@Serializable
data class GlobalPhotoRow(
    val id: String,
    @SerialName("user_id") val userId: String,
    val payload: JsonObject = JsonObject(emptyMap()),
    @SerialName("photo_path") val photoPath: String,
    @SerialName("created_at") val createdAt: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("profile_emoji") val profileEmoji: String? = null,
    @SerialName("is_premium") val isPremium: Boolean = false,
    val platform: String = "android",
)

@Serializable
data class NewActivity(
    @SerialName("user_id") val userId: String,
    val type: String,
    val visibility: String,
    val payload: JsonObject,
    val id: String = java.util.UUID.randomUUID().toString(),
    @SerialName("is_global_photo") val isGlobalPhoto: Boolean = false,
    @SerialName("photo_path") val photoPath: String? = null,
)

@Serializable
data class CheerRow(
    @SerialName("activity_id") val activityId: String,
    @SerialName("user_id") val userId: String,
    /** Missing before the reactions migration and on rows from older apps: a cheer. */
    val reaction: String? = null,
    @SerialName("created_at") val createdAt: String? = null,
)

/** What we insert; created_at is the server's. */
@Serializable
data class NewCheer(
    @SerialName("activity_id") val activityId: String,
    @SerialName("user_id") val userId: String,
    val reaction: String,
)

@Serializable
data class NewPlainCheer(
    @SerialName("activity_id") val activityId: String,
    @SerialName("user_id") val userId: String,
)

/** Same five as iPhone; `cheers` 👏 is the original. */
enum class Reaction(val raw: String, val emoji: String, val label: String) {
    CHEERS("cheers", "👏", "Cheers"),
    FIRE("fire", "🔥", "Fire"),
    LOVE("love", "😍", "Love it"),
    LOL("lol", "😂", "LOL"),
    SAME("same", "🥤", "Same");

    companion object {
        fun fromRaw(raw: String?): Reaction = entries.firstOrNull { it.raw == raw } ?: CHEERS
    }
}

@Serializable
data class NewReport(
    @SerialName("reported_activity_id") val reportedActivityId: String?,
    @SerialName("reported_user_id") val reportedUserId: String,
    @SerialName("reporter_user_id") val reporterUserId: String,
    val reason: String,
    val details: String? = null,
)

/** Postgres timestamps come back with an offset (`+00:00`), which `Instant.parse` rejects on older Android. */
fun parseTimestamp(s: String): Instant = runCatching { OffsetDateTime.parse(s).toInstant() }.getOrElse { Instant.now() }

// UI-facing shapes

data class Friend(val connectionId: String, val profile: PublicProfile)

data class FriendRequest(val connectionId: String, val profile: PublicProfile, val incoming: Boolean)

data class FeedItem(
    val id: String,
    val userId: String,
    val authorName: String,
    val authorEmoji: String?,
    val type: String,
    /** In the public profile-photos bucket. */
    val authorPhotoPath: String? = null,
    val payload: JsonObject,
    val createdAt: Instant,
    /** Who reacted with what, and when (from the server). */
    val reactions: Map<String, Reaction>,
    val reactionDates: Map<String, Instant>,
    val myReaction: Reaction?,
    val isMine: Boolean,
    /** In the activity-photos bucket; set on Global photos. */
    val photoPath: String? = null,
    val isGlobalPhoto: Boolean = false,
) {
    val cheers: Int get() = reactions.size

    /** Most-used first. */
    val topReactions: List<Reaction>
        get() = reactions.values.groupingBy { it }.eachCount().entries
            .sortedWith(compareByDescending<Map.Entry<Reaction, Int>> { it.value }.thenBy { it.key.ordinal })
            .map { it.key }
}

/** A row in the notifications bell. */
data class InboxEntry(
    val id: String,
    val userId: String,
    val name: String,
    val emoji: String?,
    val reaction: Reaction?,   // null: a friend request
    val postTitle: String?,
    val date: Instant,
    val unread: Boolean,
    /** The post they reacted to. */
    val post: FeedItem? = null,
)

/** Matches the iOS `friends_leaderboard(period)` periods. */
/** Same seven categories as the iPhone leaderboard; `column` is the profiles column to sort by. */
enum class LeaderboardPeriod(val column: String, val label: String, val isOunces: Boolean = false, val isStreak: Boolean = false) {
    WEEKLY("weekly_drinks", "This Week"),
    MONTHLY("monthly_drinks", "This Month"),
    ALL_TIME("all_time_drinks", "All Time"),
    STREAK("current_streak", "Streak", isStreak = true),
    WEEKLY_OUNCES("weekly_ounces", "Weekly Volume", isOunces = true),
    MONTHLY_OUNCES("monthly_ounces", "Monthly Volume", isOunces = true),
    ALL_TIME_OUNCES("all_time_ounces", "All-Time Volume", isOunces = true);

    fun value(p: PublicProfile): Double = when (this) {
        WEEKLY -> p.weeklyDrinks.toDouble()
        MONTHLY -> p.monthlyDrinks.toDouble()
        ALL_TIME -> p.allTimeDrinks.toDouble()
        STREAK -> p.currentStreak.toDouble()
        WEEKLY_OUNCES -> p.weeklyOunces
        MONTHLY_OUNCES -> p.monthlyOunces
        ALL_TIME_OUNCES -> p.allTimeOunces
    }
}

enum class LeaderboardScope(val label: String) { FRIENDS("Friends"), GLOBAL("Global") }

enum class ReportReason(val raw: String, val label: String) {
    INAPPROPRIATE("inappropriate", "Inappropriate"),
    SPAM("spam", "Spam"),
    OFFENSIVE("offensive", "Offensive"),
    OTHER("other", "Other"),
}
