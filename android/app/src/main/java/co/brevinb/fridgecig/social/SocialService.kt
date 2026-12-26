package co.brevinb.fridgecig.social

import co.brevinb.fridgecig.Telemetry
import android.content.Context
import android.util.Log
import co.brevinb.fridgecig.model.Badge
import co.brevinb.fridgecig.model.DrinkEntry
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.Auth
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.serializer.KotlinXSerializer
import kotlinx.serialization.json.Json
import io.github.jan.supabase.postgrest.Postgrest
import io.github.jan.supabase.postgrest.exception.PostgrestRestException
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.postgrest.query.Columns
import io.github.jan.supabase.postgrest.query.Order
import io.github.jan.supabase.postgrest.rpc
import io.github.jan.supabase.storage.Storage
import io.github.jan.supabase.storage.storage
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import java.io.File
import io.ktor.client.engine.okhttp.OkHttp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.time.Instant

/** What this person chose about themselves. Kept on device (and in Android backup). */
data class LocalProfile(
    val displayName: String,
    val friendCode: String,
    val emoji: String?,
    val isPublic: Boolean,
    val shareBadges: Boolean,
    val shareStreaks: Boolean,
    val shareDrinks: Boolean,
    /** Drink photos go to the Global feed (everyone on FridgeCig, iPhone too). */
    val sharePhotosGlobally: Boolean = true,
    /** Unique, lower-case; friends can find you by it. */
    val username: String? = null,
    /** Path in the profile-photos bucket. */
    val photoPath: String? = null,
)

/** Numbers the profile mirror publishes for leaderboards. */
data class SocialStats(
    val streak: Int,
    val weekCount: Int,
    val weekOunces: Double,
    val monthCount: Int,
    val monthOunces: Double,
    val allTimeCount: Int,
    val allTimeOunces: Double,
    val badgeIds: List<String>,
)

/**
 * Friends, leaderboards and the activity feed on the shared Supabase backend,
 * the same tables the iPhone app uses (see docs/android/supabase-plan.md).
 *
 * Every install is an anonymous Supabase user; no sign-in screen. The session is
 * kept in SharedPreferences, which Android backup restores on a new phone.
 */
class SocialService(context: Context, private val scope: CoroutineScope) {
    private val prefs = context.getSharedPreferences("social", Context.MODE_PRIVATE)

    val client: SupabaseClient = createSupabaseClient(SupabaseConfig.URL, SupabaseConfig.PUBLISHABLE_KEY) {
        httpEngine = OkHttp.create()
        // encodeDefaults: an upsert must send every column, or a value back at its
        // default (weekly drinks = 0, platform = "android") would never be written.
        defaultSerializer = KotlinXSerializer(Json { encodeDefaults = true; ignoreUnknownKeys = true })
        install(Auth)
        install(Postgrest)
        install(Storage)
    }

    private val _profile = MutableStateFlow(loadLocal())
    val profile: StateFlow<LocalProfile?> = _profile.asStateFlow()

    private val _userId = MutableStateFlow<String?>(null)
    val userId: StateFlow<String?> = _userId.asStateFlow()

    private val _friends = MutableStateFlow<List<Friend>>(emptyList())
    val friends: StateFlow<List<Friend>> = _friends.asStateFlow()

    private val _requests = MutableStateFlow<List<FriendRequest>>(emptyList())
    val requests: StateFlow<List<FriendRequest>> = _requests.asStateFlow()

    private val _blocked = MutableStateFlow<List<BlockedUser>>(emptyList())
    val blocked: StateFlow<List<BlockedUser>> = _blocked.asStateFlow()

    /** The other person's id → our connection with them, whatever its status. */
    private var connectionsByUser: Map<String, ConnectionRow> = emptyMap()

    private val _feed = MutableStateFlow<List<FeedItem>>(emptyList())
    val feed: StateFlow<List<FeedItem>> = _feed.asStateFlow()

    /** Everyone's Global photos, iPhone and Android, newest first. */
    private val _global = MutableStateFlow<List<FeedItem>>(emptyList())
    val global: StateFlow<List<FeedItem>> = _global.asStateFlow()
    private val photoCache = LruCache<String, Bitmap>(40)
    private val avatarCache = LruCache<String, Bitmap>(100)

    private val _error = MutableStateFlow<String?>(null)
    val error: StateFlow<String?> = _error.asStateFlow()

    private val sessionLock = Mutex()
    private var mirrorJob: Job? = null
    private var lastStats: SocialStats? = null

    // Session

    /** The signed-in user's id, signing in anonymously the first time. */
    suspend fun ensureSession(): String? {
        _userId.value?.let { return it }
        // Runs in the app scope, so a screen closing can't cancel a sign-in halfway.
        return scope.async {
            sessionLock.withLock {
                _userId.value ?: try {
                    client.auth.awaitInitialization()
                    (client.auth.currentUserOrNull()?.id ?: run {
                        client.auth.signInAnonymously()
                        client.auth.currentUserOrNull()?.id
                    }).also { _userId.value = it }
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    report(e, "sign-in")
                    null
                }
            }
        }.await()
    }

    // Local profile

    private fun loadLocal(): LocalProfile? {
        val name = prefs.getString("displayName", null) ?: return null
        return LocalProfile(
            displayName = name,
            friendCode = prefs.getString("friendCode", null) ?: newFriendCode().also { prefs.edit().putString("friendCode", it).apply() },
            emoji = prefs.getString("emoji", null),
            isPublic = prefs.getBoolean("isPublic", true),
            shareBadges = prefs.getBoolean("shareBadges", true),
            shareStreaks = prefs.getBoolean("shareStreaks", true),
            shareDrinks = prefs.getBoolean("shareDrinks", true),
            sharePhotosGlobally = prefs.getBoolean("sharePhotosGlobally", true),
            username = prefs.getString("username", null),
            photoPath = prefs.getString("photoPath", null),
        )
    }

    private fun saveLocal(p: LocalProfile) {
        prefs.edit()
            .putString("displayName", p.displayName)
            .putString("friendCode", p.friendCode)
            .putString("emoji", p.emoji)
            .putBoolean("isPublic", p.isPublic)
            .putBoolean("shareBadges", p.shareBadges)
            .putBoolean("shareStreaks", p.shareStreaks)
            .putBoolean("shareDrinks", p.shareDrinks)
            .putBoolean("sharePhotosGlobally", p.sharePhotosGlobally)
            .putString("username", p.username)
            .putString("photoPath", p.photoPath)
            .apply()
        _profile.value = p
    }

    /** First-time setup from the Social tab. Returns an error message, or null on success. */
    suspend fun createProfile(displayName: String, emoji: String?, stats: SocialStats): String? {
        val name = displayName.trim().take(40)
        if (name.isEmpty()) return "Pick a display name."
        val p = LocalProfile(name, newFriendCode(), emoji, isPublic = true, shareBadges = true, shareStreaks = true, shareDrinks = true)
        lastStats = stats
        // Saved locally only once the server has it, so a failed setup can simply be retried.
        val saved = scope.async { mirrorNow(p) }.await()
        if (saved != null) {
            saveLocal(saved)
            Telemetry.profileCreated()
            return null
        }
        return _error.value.also { _error.value = null } ?: "Couldn't reach the server. Check your connection."
    }

    fun updateProfile(transform: (LocalProfile) -> LocalProfile) {
        val current = _profile.value ?: return
        saveLocal(transform(current))
        scheduleMirror(lastStats)
    }

    // Profile mirror

    /** Publishes the profile and leaderboard numbers a moment after the last change. */
    fun scheduleMirror(stats: SocialStats?) {
        if (stats != null) lastStats = stats
        if (_profile.value == null) return
        mirrorJob?.cancel()
        mirrorJob = scope.launch {
            delay(2_000)
            _profile.value?.let { p -> mirrorNow(p)?.let { if (it != p) saveLocal(it) } }
        }
    }

    /** Writes the profile; returns it (friend code possibly re-rolled), or null on failure. */
    private suspend fun mirrorNow(p: LocalProfile): LocalProfile? {
        val s = lastStats ?: SocialStats(0, 0, 0.0, 0, 0.0, 0, 0.0, emptyList())
        val id = ensureSession() ?: return null
        fun row(code: String) = ProfileRow(
            id = id,
            displayName = p.displayName,
            friendCode = code,
            isPublic = p.isPublic,
            currentStreak = s.streak,
            weeklyDrinks = s.weekCount,
            weeklyOunces = s.weekOunces,
            monthlyDrinks = s.monthCount,
            monthlyOunces = s.monthOunces,
            allTimeDrinks = s.allTimeCount,
            allTimeOunces = s.allTimeOunces,
            entryCount = s.allTimeCount,
            averageOuncesPerEntry = if (s.allTimeCount > 0) s.allTimeOunces / s.allTimeCount else 0.0,
            statsUpdatedAt = Instant.now().toString(),
            earnedBadgeIds = s.badgeIds,
            profileEmoji = p.emoji,
            sharePhotosGlobally = p.sharePhotosGlobally,
            username = p.username,
            profilePhotoPath = p.photoPath,
        )
        var code = p.friendCode
        var current = p
        repeat(3) {
            try {
                client.from("profiles").upsert(row(code)) { onConflict = "id" }
                return current.copy(friendCode = code)
            } catch (e: CancellationException) {
                throw e
            } catch (e: PostgrestRestException) {
                // Someone else has this friend code: roll a new one.
                when {
                    // Someone took this username first: drop it rather than fail the whole mirror.
                    e.code == "23505" && e.message.orEmpty().contains("username") -> current = current.copy(username = null)
                    e.code == "23505" -> code = newFriendCode()
                    else -> { report(e, "profile"); return null }
                }
            } catch (e: Exception) {
                report(e, "profile"); return null
            }
        }
        return null
    }

    // Friends

    suspend fun refreshFriends() {
        val me = ensureSession() ?: return
        if (_profile.value == null) return
        runCatching {
            val connections = client.from("friend_connections").select().decodeList<ConnectionRow>()
            val otherIds = connections.map { if (it.requesterId == me) it.targetId else it.requesterId }.distinct()
            val profiles = if (otherIds.isEmpty()) emptyMap() else client.from("profiles")
                .select { filter { isIn("id", otherIds) } }
                .decodeList<PublicProfile>().associateBy { it.id }
            val friends = mutableListOf<Friend>()
            val requests = mutableListOf<FriendRequest>()
            for (c in connections) {
                val other = profiles[if (c.requesterId == me) c.targetId else c.requesterId] ?: continue
                when (c.status) {
                    "accepted" -> friends += Friend(c.id, other)
                    "pending" -> requests += FriendRequest(c.id, other, incoming = c.targetId == me)
                }
            }
            _friends.value = friends.sortedBy { it.profile.displayName.lowercase() }
            _requests.value = requests
            connectionsByUser = connections.associateBy { if (it.requesterId == me) it.targetId else it.requesterId }
            _blocked.value = connections.filter { it.status == "blocked" && it.blockedBy == me }.map { c ->
                val other = if (c.requesterId == me) c.targetId else c.requesterId
                BlockedUser(c.id, other, blockedNames()[other] ?: "Blocked user")
            }
        }.onFailure { report(it, "friends") }
    }

    /** Looks up someone by username ("@" optional). */
    suspend fun findByUsername(name: String): PublicProfile? {
        ensureSession() ?: return null
        val clean = name.trim().removePrefix("@").lowercase()
        if (!USERNAME.matches(clean)) return null
        return runCatching {
            client.from("profiles").select { filter { eq("username", clean) } }.decodeSingleOrNull<PublicProfile>()
        }.onFailure { report(it, "find username") }.getOrNull()
    }

    /** Claims (or clears, with null) a username. Returns an error message, or null on success. */
    suspend fun setUsername(name: String?): String? {
        val me = ensureSession() ?: return "Couldn't reach the server."
        val current = _profile.value ?: return "Set up your profile first."
        val clean = name?.trim()?.removePrefix("@")?.lowercase()?.ifEmpty { null }
        if (clean != null && !USERNAME.matches(clean)) return "3–20 letters, numbers or underscores."
        if (clean == current.username) return null
        return try {
            client.from("profiles").update({ set("username", clean) }) { filter { eq("id", me) } }
            saveLocal(current.copy(username = clean))
            null
        } catch (e: PostgrestRestException) {
            if (e.code == "23505") "@$clean is taken." else e.message ?: "Couldn't save your username."
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            "Couldn't reach the server."
        }
    }

    /** Uploads a new profile photo (JPEG bytes), or removes it with null. Returns an error message, or null. */
    suspend fun setProfilePhoto(jpeg: ByteArray?): String? {
        val me = ensureSession() ?: return "Couldn't reach the server."
        val current = _profile.value ?: return "Set up your profile first."
        return try {
            // A new name each time so nobody keeps seeing a cached old photo.
            val path = jpeg?.let { "$me/avatar-${System.currentTimeMillis()}.jpg" }
            if (path != null) client.storage.from(AVATAR_BUCKET).upload(path, jpeg) { upsert = true }
            client.from("profiles").update({ set("profile_photo_path", path) }) { filter { eq("id", me) } }
            current.photoPath?.let { old -> runCatching { client.storage.from(AVATAR_BUCKET).delete(old) } }
            saveLocal(current.copy(photoPath = path))
            null
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            report(e, "profile photo")
            "Couldn't save your photo."
        }
    }

    /** A profile photo, small and cached. The bucket is public, so no session is needed. */
    suspend fun avatar(path: String): Bitmap? {
        avatarCache.get(path)?.let { return it }
        val bytes = runCatching { client.storage.from(AVATAR_BUCKET).downloadPublic(path) }.getOrNull() ?: return null
        val bitmap = decodeSampled(bytes, 256) ?: return null
        avatarCache.put(path, bitmap)
        return bitmap
    }

    /** Looks up someone by friend code. */
    suspend fun findByCode(code: String): PublicProfile? {
        ensureSession() ?: return null
        val clean = code.trim().uppercase().filter { it.isLetterOrDigit() }
        if (clean.length !in 6..10) return null
        return runCatching {
            client.from("profiles").select { filter { eq("friend_code", clean) } }.decodeSingleOrNull<PublicProfile>()
        }.onFailure { report(it, "find friend") }.getOrNull()
    }

    /** Returns an error message, or null when the request was sent. */
    suspend fun sendRequest(target: PublicProfile): String? {
        val me = ensureSession() ?: return "Couldn't reach the server."
        if (target.id == me) return "That's your own code."
        return try {
            client.from("friend_connections").insert(NewConnection(me, target.id))
            Telemetry.friendRequestSent()
            refreshFriends()
            null
        } catch (e: PostgrestRestException) {
            if (e.code == "23505") "You're already connected (or there's a request waiting)." else e.message ?: "Couldn't send the request."
        } catch (e: Exception) {
            e.message ?: "Couldn't send the request."
        }
    }

    suspend fun accept(connectionId: String) = mutate("accept") {
        client.from("friend_connections").update({ set("status", "accepted") }) { filter { eq("id", connectionId) } }
        Telemetry.friendRequestAccepted()
    }

    /** Unfriend, decline or cancel. */
    suspend fun remove(connectionId: String) = mutate("remove") {
        client.from("friend_connections").delete { filter { eq("id", connectionId) } }
    }

    suspend fun block(connectionId: String) = mutate("block") {
        val me = ensureSession() ?: return@mutate
        connectionsByUser.entries.firstOrNull { it.value.id == connectionId }?.let { (userId, _) ->
            val name = _friends.value.firstOrNull { it.profile.id == userId }?.profile?.displayName
                ?: _requests.value.firstOrNull { it.profile.id == userId }?.profile?.displayName
            if (name != null) rememberBlockedName(userId, name)
        }
        setBlocked(connectionId, me)
    }

    /** Blocks anyone, friend or not: from the feed, a leaderboard or their profile. */
    suspend fun blockUser(userId: String, displayName: String) = mutate("block") {
        val me = ensureSession() ?: return@mutate
        rememberBlockedName(userId, displayName)
        // Blocking needs a connection row between the two of us; make one if there isn't.
        val id = connectionsByUser[userId]?.id
            ?: client.from("friend_connections").insert(NewConnection(me, userId)) { select() }.decodeSingle<ConnectionRow>().id
        setBlocked(id, me)
    }

    suspend fun unblock(user: BlockedUser) = mutate("unblock") {
        client.from("friend_connections").delete { filter { eq("id", user.connectionId) } }
    }

    private suspend fun setBlocked(connectionId: String, me: String) {
        client.from("friend_connections").update({
            set("status", "blocked")
            set("blocked_by", me)
        }) { filter { eq("id", connectionId) } }
    }

    private fun blockedNames(): Map<String, String> =
        prefs.getStringSet("blocked_names", emptySet()).orEmpty()
            .mapNotNull { e -> e.split('\u0000', limit = 2).takeIf { it.size == 2 }?.let { it[0] to it[1] } }.toMap()

    private fun rememberBlockedName(userId: String, name: String) {
        val all = blockedNames() + (userId to name)
        prefs.edit().putStringSet("blocked_names", all.map { "${it.key}\u0000${it.value}" }.toSet()).apply()
    }

    /** Anyone's public profile (hidden if they blocked us, or we them). */
    suspend fun profile(userId: String): PublicProfile? {
        ensureSession() ?: return null
        return runCatching {
            client.from("profiles").select { filter { eq("id", userId) } }.decodeSingleOrNull<PublicProfile>()
        }.onFailure { report(it, "profile") }.getOrNull()
    }

    /** Our relationship with someone, for the profile sheet's buttons. */
    fun connection(userId: String): ConnectionRow? = connectionsByUser[userId]

    private suspend fun mutate(what: String, block: suspend () -> Unit) {
        runCatching { block() }.onFailure { report(it, what) }
        refreshFriends()
        refreshFeed()
    }

    // Leaderboard

    /**
     * Friends: you plus accepted friends. Global: every public profile, iPhone and
     * Android alike (iPhone profiles are mirrored here). Suspicious accounts are left out,
     * and blocked people are hidden by the database.
     */
    suspend fun leaderboard(period: LeaderboardPeriod, scope: LeaderboardScope): List<LeaderEntry> {
        val me = ensureSession() ?: return emptyList()
        val friendIds = _friends.value.map { it.profile.id }
        return runCatching {
            client.from("profiles").select {
                filter {
                    eq("is_suspicious", false)
                    when (scope) {
                        LeaderboardScope.FRIENDS -> isIn("id", friendIds + me)
                        LeaderboardScope.GLOBAL -> eq("is_public", true)
                    }
                }
                order(period.column, Order.DESCENDING)
                limit(100)
            }.decodeList<PublicProfile>().map { LeaderEntry(it, period.value(it), it.id == me) }
        }.onFailure { report(it, "leaderboard") }.getOrDefault(emptyList())
    }

    // Feed

    suspend fun refreshFeed() {
        val me = ensureSession() ?: return
        if (_profile.value == null) return
        runCatching {
            // RLS returns own posts plus friends' Friends/Public posts (Global photos included,
            // as on iPhone, where friends see them in the feed too).
            val rows = client.from("activities").select(Columns.raw("*, profiles!activities_user_id_fkey(display_name, profile_emoji, profile_photo_path, is_premium)")) {
                order("created_at", Order.DESCENDING)
                limit(100)
            }.decodeList<ActivityRow>()
            val cheers = if (rows.isEmpty()) emptyList() else loadCheers(rows.map { it.id })
            val byActivity = cheers.groupBy { it.activityId }
            _feed.value = rows.filter { it.visibility != "Only Me" || it.userId == me }.map { r ->
                val c = byActivity[r.id].orEmpty()
                FeedItem(
                    id = r.id,
                    userId = r.userId,
                    authorName = r.profiles?.displayName ?: "Someone",
                    authorEmoji = r.profiles?.profileEmoji,
                    authorPhotoPath = r.profiles?.profilePhotoPath,
                    type = r.type,
                    payload = r.payload,
                    createdAt = parseTimestamp(r.createdAt),
                    reactions = c.associate { it.userId to Reaction.fromRaw(it.reaction) },
                    reactionDates = c.mapNotNull { x -> x.createdAt?.let { x.userId to parseTimestamp(it) } }.toMap(),
                    myReaction = c.firstOrNull { it.userId == me }?.let { Reaction.fromRaw(it.reaction) },
                    isMine = r.userId == me,
                    photoPath = r.photoPath,
                )
            }
        }.onFailure { report(it, "feed") }
    }

    /** Cheers with their reaction; plain cheers if the reactions migration isn't live yet. */
    private suspend fun loadCheers(ids: List<String>): List<CheerRow> =
        runCatching {
            client.from("cheers").select(Columns.raw("activity_id, user_id, reaction, created_at")) {
                filter { isIn("activity_id", ids) }
            }.decodeList<CheerRow>()
        }.getOrElse {
            if (it is CancellationException) throw it
            client.from("cheers").select(Columns.raw("activity_id, user_id, created_at")) {
                filter { isIn("activity_id", ids) }
            }.decodeList<CheerRow>()
        }

    /** Tap: 👏, or take your reaction back. */
    suspend fun toggleCheer(item: FeedItem) = setReaction(item, if (item.myReaction == null) Reaction.CHEERS else null)

    /** Sets (null removes) your reaction. Changing it is delete + insert. */
    suspend fun setReaction(item: FeedItem, reaction: Reaction?) {
        val me = ensureSession() ?: return
        // Optimistic, so the button responds immediately (the post can be in both feeds).
        fun update(list: List<FeedItem>) = list.map {
            if (it.id != item.id) it else it.copy(
                reactions = if (reaction == null) it.reactions - me else it.reactions + (me to reaction),
                myReaction = reaction,
            )
        }
        _feed.value = update(_feed.value)
        _global.value = update(_global.value)
        if (reaction != null) Telemetry.reactionSent(reaction.raw, isGlobal = item.isGlobalPhoto)
        runCatching {
            client.from("cheers").delete { filter { eq("activity_id", item.id); eq("user_id", me) } }
            if (reaction != null) {
                runCatching { client.from("cheers").insert(NewCheer(item.id, me, reaction.raw)) }
                    .getOrElse {
                        if (it is CancellationException) throw it
                        // Reactions column not deployed yet: still count it, as a cheer.
                        client.from("cheers").insert(NewPlainCheer(item.id, me))
                    }
            }
        }.onFailure { report(it, "reaction"); refreshFeed() }
    }

    // Notifications bell

    private val _inboxSeen = MutableStateFlow(prefs.getStringSet("inbox_seen", emptySet()).orEmpty())
    val inboxSeen: StateFlow<Set<String>> = _inboxSeen.asStateFlow()

    /** Marks everything currently in the bell as seen. */
    fun markInboxRead(ids: Collection<String>) {
        val all = (_inboxSeen.value + ids).toList().takeLast(1000).toSet()
        _inboxSeen.value = all
        prefs.edit().putStringSet("inbox_seen", all).putBoolean("inbox_primed", true).apply()
    }

    /** The first time, everything already there is old news rather than 40 unread. */
    fun primeInboxIfNeeded(ids: Collection<String>) {
        if (prefs.getBoolean("inbox_primed", false) || ids.isEmpty()) return
        markInboxRead(ids)
    }

    suspend fun deleteActivity(item: FeedItem) {
        runCatching { client.from("activities").delete { filter { eq("id", item.id) } } }
            .onFailure { report(it, "delete post") }
        _global.value = _global.value.filter { it.id != item.id }
        item.photoPath?.let { path -> runCatching { client.storage.from(PHOTO_BUCKET).delete(path) } }
        refreshFeed()
    }

    suspend fun report(item: FeedItem, reason: ReportReason, details: String?) {
        val me = ensureSession() ?: return
        runCatching {
            client.from("content_reports").insert(NewReport(item.id, item.userId, me, reason.raw, details?.take(500)))
        }.onFailure { report(it, "report") }
        // One report takes it off the Global feed for everyone; drop it here right away.
        _global.value = _global.value.filter { it.id != item.id }
    }

    // Posting (payload keys match the iOS ActivityPayload so both apps can read each other's posts)

    /** Who `postDrink` would show this to, as iOS `PostVisibility` raw values. */
    fun visibility(entry: DrinkEntry, confess: Boolean): String {
        val p = _profile.value
        return when {
            p == null || !p.shareDrinks || (entry.brand.isRegularCoke && !confess) -> "Only Me"
            entry.photoFilename != null && p.sharePhotosGlobally -> "Public"
            else -> "Friends"
        }
    }

    /** `photo` is the drink's stored photo; with Global sharing on it goes to the Global feed. */
    fun postDrink(entry: DrinkEntry, photo: File? = null) {
        val p = _profile.value ?: return
        if (!p.shareDrinks) return
        val global = photo != null && photo.exists() && p.sharePhotosGlobally
        post("drinkLog", globalPhoto = if (global) photo else null, payload = buildJsonObject {
            put("drinkType", entry.type.raw)
            put("drinkEntryID", entry.id)
            put("drinkOunces", entry.ounces)
            // iPhone apps before 2.6.1 can't read a post with the Regular Coke brand.
            if (entry.brand.isRegularCoke) put(co.brevinb.fridgecig.logic.RegularCokeShame.PAYLOAD_KEY, true)
            else put("drinkBrand", entry.brand.raw)
            entry.note?.takeIf { it.isNotBlank() }?.let { put("drinkNote", it.take(280)) }
            entry.rating?.let { put("drinkRating", it.value) }
            entry.specialEdition?.let { put("drinkSpecialEdition", it.raw) }
            entry.stateCode?.let { put("drinkStateCode", it) }
        })
    }

    fun postBadge(badge: Badge) {
        val p = _profile.value ?: return
        if (!p.shareBadges) return
        post("badgeUnlock", buildJsonObject {
            put("badgeID", badge.id)
            put("badgeTitle", badge.title)
            put("badgeIcon", badge.icon)
            put("badgeRarity", badge.rarity.name.lowercase())
        })
    }

    /** Posts 7/30/100/365-day streaks once each. */
    fun postStreakIfMilestone(streak: Int) {
        val p = _profile.value ?: return
        // A broken streak can earn the same milestone again.
        if (streak < prefs.getInt("lastStreakPosted", 0)) prefs.edit().putInt("lastStreakPosted", 0).apply()
        if (streak !in STREAK_MILESTONES) return
        if (prefs.getInt("lastStreakPosted", 0) == streak) return
        prefs.edit().putInt("lastStreakPosted", streak).apply()
        if (!p.shareStreaks) return
        post("streakMilestone", buildJsonObject {
            put("streakDays", streak)
            put("streakMessage", "$streak days in a row")
        })
    }

    /** Removes the feed post for a deleted drink. */
    fun deleteDrinkPost(entryId: String) {
        if (_profile.value == null) return
        scope.launch {
            val me = ensureSession() ?: return@launch
            runCatching {
                client.from("activities").delete {
                    filter { eq("user_id", me); eq("payload->>drinkEntryID", entryId) }
                }
            }.onFailure { report(it, "delete post") }
        }
    }

    private fun post(type: String, payload: JsonObject, globalPhoto: File? = null) {
        scope.launch {
            val me = ensureSession() ?: return@launch
            val id = java.util.UUID.randomUUID().toString()
            // Upload first, so the post never points at a photo that isn't there.
            val path = globalPhoto?.let { file ->
                val path = "$me/$id.jpg"
                runCatching {
                    client.storage.from(PHOTO_BUCKET).upload(path, file.readBytes()) { upsert = true }
                    path
                }.onFailure { report(it, "photo upload") }.getOrNull()
            }
            val row = if (path != null) {
                NewActivity(me, type, "Public", JsonObject(payload + ("hasPhoto" to kotlinx.serialization.json.JsonPrimitive(true))), id, isGlobalPhoto = true, photoPath = path)
            } else {
                NewActivity(me, type, "Friends", payload, id)
            }
            runCatching { client.from("activities").insert(row) }
                .onFailure { report(it, "post") }
            if (path != null) refreshGlobal()
        }
    }

    // Global photos

    suspend fun refreshGlobal() {
        val me = ensureSession() ?: return
        runCatching {
            val rows = client.postgrest.rpc("global_photos", buildJsonObject { put("max_rows", 60) })
                .decodeList<GlobalPhotoRow>()
            val cheers = if (rows.isEmpty()) emptyList() else loadCheers(rows.map { it.id })
            val byActivity = cheers.groupBy { it.activityId }
            _global.value = rows.map { r ->
                val c = byActivity[r.id].orEmpty()
                FeedItem(
                    id = r.id,
                    userId = r.userId,
                    authorName = r.displayName,
                    authorEmoji = r.profileEmoji,
                    type = "drinkLog",
                    payload = r.payload,
                    createdAt = parseTimestamp(r.createdAt),
                    reactions = c.associate { it.userId to Reaction.fromRaw(it.reaction) },
                    reactionDates = c.mapNotNull { x -> x.createdAt?.let { x.userId to parseTimestamp(it) } }.toMap(),
                    myReaction = c.firstOrNull { it.userId == me }?.let { Reaction.fromRaw(it.reaction) },
                    isMine = r.userId == me,
                    photoPath = r.photoPath,
                    isGlobalPhoto = true,
                )
            }
        }.onFailure { report(it, "global feed") }
    }

    /** A Global or feed photo, downsized for the screen and cached. */
    suspend fun photo(path: String, maxSide: Int = 1200): Bitmap? {
        photoCache.get(path)?.let { return it }
        ensureSession() ?: return null
        val bytes = runCatching { client.storage.from(PHOTO_BUCKET).downloadAuthenticated(path) }.getOrNull() ?: return null
        val bitmap = decodeSampled(bytes, maxSide) ?: return null
        photoCache.put(path, bitmap)
        return bitmap
    }

    private fun decodeSampled(bytes: ByteArray, maxSide: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSide) sample *= 2
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    /** "Delete all data": removes the server profile (friends, posts and cheers cascade) and the local one. */
    suspend fun deleteAccount() {
        val me = ensureSession()
        if (me != null) {
            runCatching { client.from("profiles").delete { filter { eq("id", me) } } }.onFailure { report(it, "delete profile") }
            // A fresh anonymous account next time, with nothing attached.
            runCatching { client.auth.signOut() }
            _userId.value = null
        }
        prefs.edit().clear().apply()
        _profile.value = null
        _friends.value = emptyList()
        _requests.value = emptyList()
        _feed.value = emptyList()
    }

    private fun report(e: Throwable, context: String) {
        if (e is CancellationException) return  // A screen went away; not an error.
        Log.w("Social", "$context failed", e)
        _error.value = when {
            e is PostgrestRestException -> "Something went wrong ($context)."
            else -> "Couldn't reach the server. Check your connection."
        }
    }

    fun clearError() { _error.value = null }

    companion object {
        val STREAK_MILESTONES = setOf(7, 30, 100, 365)
        const val PHOTO_BUCKET = "activity-photos"
        const val AVATAR_BUCKET = "profile-photos"
        val USERNAME = Regex("^[a-z0-9_]{3,20}$")

        /** Same alphabet as iOS (no 0/O/1/I), 8 characters. */
        fun newFriendCode(): String {
            val chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
            val rng = java.security.SecureRandom()
            return (1..8).map { chars[rng.nextInt(chars.length)] }.joinToString("")
        }
    }
}
