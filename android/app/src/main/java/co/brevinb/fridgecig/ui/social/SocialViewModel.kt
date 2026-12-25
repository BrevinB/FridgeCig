package co.brevinb.fridgecig.ui.social

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import co.brevinb.fridgecig.FridgeCigApp
import co.brevinb.fridgecig.social.FeedItem
import co.brevinb.fridgecig.social.LeaderboardPeriod
import co.brevinb.fridgecig.social.BlockedUser
import co.brevinb.fridgecig.social.ConnectionRow
import co.brevinb.fridgecig.social.LeaderEntry
import co.brevinb.fridgecig.social.LeaderboardScope
import co.brevinb.fridgecig.social.LocalProfile
import co.brevinb.fridgecig.social.PublicProfile
import co.brevinb.fridgecig.social.ReportReason
import co.brevinb.fridgecig.social.InboxEntry
import co.brevinb.fridgecig.social.Reaction
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

class SocialViewModel : ViewModel() {
    private val container = FridgeCigApp.instance.container
    private val social = container.social

    val profile = social.profile
    val friends = social.friends
    val requests = social.requests
    val feed = social.feed
    val global = social.global
    val blocked = social.blocked
    val error = social.error

    private val _period = MutableStateFlow(LeaderboardPeriod.WEEKLY)
    val period: StateFlow<LeaderboardPeriod> = _period.asStateFlow()

    private val _scope = MutableStateFlow(LeaderboardScope.FRIENDS)
    val scope: StateFlow<LeaderboardScope> = _scope.asStateFlow()

    private val _leaderboard = MutableStateFlow<List<LeaderEntry>>(emptyList())
    val leaderboard: StateFlow<List<LeaderEntry>> = _leaderboard.asStateFlow()

    private val _refreshing = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = _refreshing.asStateFlow()

    fun refresh() = viewModelScope.launch {
        if (profile.value == null) return@launch
        _refreshing.value = true
        social.refreshFriends()
        social.refreshFeed()
        social.refreshGlobal()
        reloadLeaderboard()
        _refreshing.value = false
    }

    private suspend fun reloadLeaderboard() {
        _leaderboard.value = social.leaderboard(_period.value, _scope.value)
    }

    fun setPeriod(p: LeaderboardPeriod) = viewModelScope.launch {
        _period.value = p
        reloadLeaderboard()
    }

    fun setScope(s: LeaderboardScope) = viewModelScope.launch {
        _scope.value = s
        reloadLeaderboard()
    }

    suspend fun createProfile(name: String, emoji: String?): String? =
        social.createProfile(name, emoji, container.socialStats()).also { if (it == null) refresh() }

    fun updateProfile(transform: (LocalProfile) -> LocalProfile) = social.updateProfile(transform)

    suspend fun findByCode(code: String): PublicProfile? = social.findByCode(code)
    /** A friend code, or a username (with or without "@"). */
    suspend fun find(query: String): PublicProfile? {
        val q = query.trim()
        return if (q.startsWith("@")) social.findByUsername(q) else social.findByCode(q) ?: social.findByUsername(q)
    }
    suspend fun setUsername(name: String?): String? = social.setUsername(name)
    suspend fun setProfilePhoto(jpeg: ByteArray?): String? = social.setProfilePhoto(jpeg)
    suspend fun avatar(path: String) = social.avatar(path)
    suspend fun sendRequest(p: PublicProfile): String? = social.sendRequest(p)

    fun accept(id: String) = viewModelScope.launch { social.accept(id); reloadLeaderboard() }
    fun remove(id: String) = viewModelScope.launch { social.remove(id); reloadLeaderboard() }
    fun block(id: String) = viewModelScope.launch { social.block(id); reloadLeaderboard() }
    fun blockUser(userId: String, name: String) = viewModelScope.launch { social.blockUser(userId, name); reloadLeaderboard() }
    fun unblock(user: BlockedUser) = viewModelScope.launch { social.unblock(user); reloadLeaderboard() }

    suspend fun profile(userId: String): PublicProfile? = social.profile(userId)
    fun connection(userId: String): ConnectionRow? = social.connection(userId)
    val myId get() = social.userId.value

    suspend fun photo(path: String) = social.photo(path)

    fun cheer(item: FeedItem) = viewModelScope.launch { social.toggleCheer(item) }
    fun react(item: FeedItem, reaction: Reaction?) = viewModelScope.launch { social.setReaction(item, reaction) }

    /** Name and emoji for someone who reacted (friends and requests are what we know). */
    fun person(userId: String): Pair<String, String?>? {
        friends.value.firstOrNull { it.profile.id == userId }?.let { return it.profile.displayName to it.profile.profileEmoji }
        requests.value.firstOrNull { it.profile.id == userId }?.let { return it.profile.displayName to it.profile.profileEmoji }
        return null
    }

    /** Reactions on my posts and incoming friend requests, newest first. */
    val inbox: StateFlow<List<InboxEntry>> = combine(feed, requests, friends, social.inboxSeen) { feed, requests, _, seen ->
        val me = social.userId.value
        val reactions = feed.filter { it.isMine }.flatMap { post ->
            post.reactions.filterKeys { it != me }.map { (uid, r) ->
                val who = person(uid)
                InboxEntry(
                    id = "${post.id}|$uid|${r.raw}",
                    userId = uid,
                    name = who?.first ?: "Someone",
                    emoji = who?.second,
                    reaction = r,
                    postTitle = postTitle(post),
                    date = post.reactionDates[uid] ?: post.createdAt,
                    unread = false,
                    post = post,
                )
            }
        }
        val reqs = requests.filter { it.incoming }.map {
            InboxEntry("request|${it.connectionId}", it.profile.id, it.profile.displayName, it.profile.profileEmoji, null, null, java.time.Instant.now(), false)
        }
        val all = reactions + reqs
        social.primeInboxIfNeeded(all.filter { it.reaction != null }.map { it.id })
        all.map { it.copy(unread = it.id !in social.inboxSeen.value) }.sortedByDescending { it.date }
    }.stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    fun markInboxRead() = social.markInboxRead(inbox.value.map { it.id })

    private fun postTitle(post: FeedItem): String = when (post.type) {
        "badgeUnlock" -> (post.payload["badgeTitle"] as? kotlinx.serialization.json.JsonPrimitive)?.content?.let { "your $it badge" } ?: "your badge"
        "streakMilestone" -> (post.payload["streakDays"] as? kotlinx.serialization.json.JsonPrimitive)?.content?.let { "your $it-day streak" } ?: "your streak"
        else -> co.brevinb.fridgecig.model.DrinkType.fromRaw((post.payload["drinkType"] as? kotlinx.serialization.json.JsonPrimitive)?.content)
            ?.let { "your ${it.displayName}${if (post.photoPath != null) " photo" else ""}" } ?: "your drink"
    }
    fun deletePost(item: FeedItem) = viewModelScope.launch { social.deleteActivity(item) }
    fun report(item: FeedItem, reason: ReportReason) = viewModelScope.launch { social.report(item, reason, null) }

    fun clearError() = social.clearError()
}
