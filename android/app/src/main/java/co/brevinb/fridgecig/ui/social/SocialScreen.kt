package co.brevinb.fridgecig.ui.social

import co.brevinb.fridgecig.Telemetry
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.Color
import androidx.compose.runtime.produceState
import androidx.compose.foundation.Image
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.ui.draw.clip
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material.icons.filled.Notifications
import co.brevinb.fridgecig.social.Reaction
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.PrimaryTabRow
import androidx.compose.material3.Switch
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.Volume
import co.brevinb.fridgecig.logic.RegularCokeShame
import co.brevinb.fridgecig.social.FeedItem
import co.brevinb.fridgecig.social.LeaderboardPeriod
import co.brevinb.fridgecig.social.LeaderboardScope
import co.brevinb.fridgecig.social.LocalProfile
import co.brevinb.fridgecig.social.PublicProfile
import co.brevinb.fridgecig.social.ReportReason
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.SectionCard
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import java.time.Duration
import java.time.Instant

private val EMOJIS = listOf("🥤", "🧊", "😎", "🔥", "⚡️", "🦄", "🐐", "👑", "🍟", "🌵", "🎸", "🚀")

private enum class SocialTab(val label: String) { LEADERBOARD("Leaderboard"), FEED("Feed"), FRIENDS("Friends") }
private enum class FeedScope(val label: String) { FRIENDS("Friends"), GLOBAL("Global") }

@Composable
fun SocialScreen(state: UiState, vm: SocialViewModel = viewModel()) {
    val profile by vm.profile.collectAsState()
    val error by vm.error.collectAsState()

    LaunchedEffect(profile != null) { vm.refresh() }

    Column(Modifier.fillMaxSize()) {
        val p = profile
        if (p == null) {
            SetupProfile(vm)
        } else {
            SocialHome(state, vm, p)
        }
        error?.let { msg ->
            AlertDialog(
                onDismissRequest = vm::clearError,
                confirmButton = { TextButton(onClick = vm::clearError) { Text("OK") } },
                title = { Text("Social") },
                text = { Text(msg) },
            )
        }
    }
}

// Setup

@Composable
private fun SetupProfile(vm: SocialViewModel) {
    var name by rememberSaveable { mutableStateOf("") }
    var emoji by rememberSaveable { mutableStateOf(EMOJIS.first()) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item { Text("Social", style = MaterialTheme.typography.headlineLarge, modifier = Modifier.padding(top = 8.dp)) }
        item {
            SectionCard {
                Text("Join your friends", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                Spacer(Modifier.size(4.dp))
                Text(
                    "Add friends with a code, compare streaks on the leaderboard and cheer each other on. " +
                        "Works with friends on iPhone too. No account or sign-in needed.",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.size(16.dp))
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(40) },
                    label = { Text("Display name") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.size(12.dp))
                Text("Pick an emoji", style = MaterialTheme.typography.labelLarge)
                Spacer(Modifier.size(6.dp))
                EmojiPicker(emoji) { emoji = it }
                problem?.let {
                    Spacer(Modifier.size(8.dp))
                    Text(it, color = MaterialTheme.colorScheme.error)
                }
                Spacer(Modifier.size(16.dp))
                Button(
                    onClick = {
                        busy = true
                        scope.launch {
                            problem = vm.createProfile(name, emoji)
                            busy = false
                        }
                    },
                    enabled = name.isNotBlank() && !busy,
                    modifier = Modifier.fillMaxWidth(),
                ) { Text(if (busy) "Setting up…" else "Get Started") }
            }
        }
    }
}

@Composable
private fun EmojiPicker(selected: String?, onPick: (String) -> Unit) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        items(EMOJIS) { e ->
            Box(
                Modifier.size(44.dp).background(
                    if (e == selected) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceVariant,
                    CircleShape,
                ).clickable { onPick(e) },
                contentAlignment = Alignment.Center,
            ) { Text(e, fontSize = 22.sp) }
        }
    }
}

// Home

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SocialHome(state: UiState, vm: SocialViewModel, me: LocalProfile) {
    var tab by rememberSaveable { mutableStateOf(SocialTab.LEADERBOARD) }
    var showAdd by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var showInbox by remember { mutableStateOf(false) }
    var opened by remember { mutableStateOf<Pair<String, PublicProfile?>?>(null) }
    var feedScope by rememberSaveable { mutableStateOf(FeedScope.FRIENDS) }
    var openedPhoto by remember { mutableStateOf<FeedItem?>(null) }
    val open: (String, PublicProfile?) -> Unit = { id, p -> opened = id to p }
    val refreshing by vm.refreshing.collectAsState()
    val requests by vm.requests.collectAsState()
    val incoming = requests.count { it.incoming }

    val boardScope by vm.scope.collectAsState()
    val boardPeriod by vm.period.collectAsState()
    LaunchedEffect(tab, boardScope, boardPeriod) {
        if (tab == SocialTab.LEADERBOARD) Telemetry.leaderboardViewed(boardScope, boardPeriod)
    }
    LaunchedEffect(tab, feedScope) {
        if (tab == SocialTab.FEED && feedScope == FeedScope.GLOBAL) Telemetry.globalFeedOpened()
    }

    PullToRefreshBox(isRefreshing = refreshing, onRefresh = { vm.refresh() }, modifier = Modifier.fillMaxSize()) {
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Social", style = MaterialTheme.typography.headlineLarge, modifier = Modifier.weight(1f))
                    val inbox by vm.inbox.collectAsState()
                    val unread = inbox.count { it.unread }
                    IconButton(onClick = { showInbox = true }) {
                        BadgedBox(badge = { if (unread > 0) Badge { Text(if (unread > 9) "9+" else "$unread") } }) {
                            Icon(Icons.Filled.Notifications, if (unread > 0) "Notifications, $unread new" else "Notifications")
                        }
                    }
                    IconButton(onClick = { showAdd = true }) { Icon(Icons.Filled.PersonAdd, "Add friend") }
                    IconButton(onClick = { showSettings = true }) { Icon(Icons.Filled.Settings, "Social settings") }
                }
            }
            item { MyCard(me) }
            item {
                PrimaryTabRow(selectedTabIndex = tab.ordinal) {
                    SocialTab.entries.forEach { t ->
                        Tab(
                            selected = tab == t,
                            onClick = {
                                if (tab != t) Telemetry.socialSectionViewed(t.label)
                                tab = t
                            },
                            text = { Text(if (t == SocialTab.FRIENDS && incoming > 0) "${t.label} ($incoming)" else t.label) },
                        )
                    }
                }
            }
            when (tab) {
                SocialTab.LEADERBOARD -> leaderboard(vm, state.metric, open)
                SocialTab.FEED -> feed(vm, state.metric, open, feedScope, { feedScope = it }, { openedPhoto = it })
                SocialTab.FRIENDS -> friends(vm, me, onAdd = { showAdd = true }, open)
            }
        }
    }

    // An invite link opens the add-friend dialog with the code already looked up.
    val linkCode by co.brevinb.fridgecig.ui.DeepLinks.friendCode.collectAsState()
    var addCode by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(linkCode) {
        linkCode?.let { addCode = it; showAdd = true; co.brevinb.fridgecig.ui.DeepLinks.friendCode.value = null }
    }
    if (showAdd) AddFriendDialog(vm, initialCode = addCode, onDismiss = { showAdd = false; addCode = null })
    if (showSettings) SocialSettingsDialog(vm, me, onDismiss = { showSettings = false })
    if (showInbox) InboxDialog(vm, onOpenFriends = { tab = SocialTab.FRIENDS }, onOpenPost = { openedPhoto = it }, onDismiss = { showInbox = false; vm.markInboxRead() })
    opened?.let { (id, seed) -> ProfileDialog(id, seed, vm, state.metric, onDismiss = { opened = null }) }
    openedPhoto?.let { p ->
        // Follow the live copy so reactions update while it's open.
        val global by vm.global.collectAsState()
        val live = global.firstOrNull { it.id == p.id } ?: p
        GlobalPhotoDialog(live, vm, state.metric, open = { id, seed -> openedPhoto = null; open(id, seed) }, onDismiss = { openedPhoto = null })
    }
}

@Composable
private fun MyCard(me: LocalProfile) {
    val clipboard = LocalClipboardManager.current
    val context = LocalContext.current
    SectionCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Avatar(me.emoji, me.displayName, 48, me.photoPath)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(me.displayName, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                Text("Friend code", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(me.friendCode, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold, letterSpacing = 2.sp)
            }
            IconButton(onClick = { clipboard.setText(AnnotatedString(me.friendCode)) }) {
                Icon(Icons.Filled.ContentCopy, "Copy code")
            }
            IconButton(onClick = { shareInvite(context, me, "profile") }) { Icon(Icons.Filled.Share, "Share code") }
        }
    }
}

@Composable
internal fun Avatar(emoji: String?, name: String, sizeDp: Int, photoPath: String? = null) {
    val photo by androidx.compose.runtime.produceState<android.graphics.Bitmap?>(null, photoPath) {
        value = photoPath?.let { co.brevinb.fridgecig.FridgeCigApp.instance.container.social.avatar(it) }
    }
    Box(
        Modifier.size(sizeDp.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primaryContainer, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        val bitmap = photo
        if (bitmap != null) {
            androidx.compose.foundation.Image(bitmap.asImageBitmap(), name, Modifier.fillMaxSize(),
                contentScale = androidx.compose.ui.layout.ContentScale.Crop)
        } else {
            Text(emoji ?: name.take(1).uppercase(), fontSize = (sizeDp * 0.45).sp, fontWeight = FontWeight.Bold)
        }
    }
}

// Leaderboard

private fun androidx.compose.foundation.lazy.LazyListScope.leaderboard(
    vm: SocialViewModel,
    metric: Boolean,
    open: (String, PublicProfile?) -> Unit,
) {
    item {
        val scope by vm.scope.collectAsState()
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
            LeaderboardScope.entries.forEachIndexed { i, s ->
                SegmentedButton(
                    selected = s == scope,
                    onClick = { vm.setScope(s) },
                    shape = SegmentedButtonDefaults.itemShape(i, LeaderboardScope.entries.size),
                ) { Text(s.label) }
            }
        }
    }
    item {
        val period by vm.period.collectAsState()
        LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            items(LeaderboardPeriod.entries) { p ->
                FilterChip(selected = p == period, onClick = { vm.setPeriod(p) }, label = { Text(p.label) })
            }
        }
    }
    item {
        val rows by vm.leaderboard.collectAsState()
        val period by vm.period.collectAsState()
        val scope by vm.scope.collectAsState()
        SectionCard {
            if (scope == LeaderboardScope.FRIENDS && rows.size <= 1) {
                Text("Add a friend to start a leaderboard.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            } else if (rows.isEmpty()) {
                Text("No one here yet.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            rows.forEachIndexed { i, entry ->
                val r = entry.profile
                Row(
                    Modifier.fillMaxWidth().clickable { open(r.id, r) }.padding(vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        when (i) { 0 -> "🥇"; 1 -> "🥈"; 2 -> "🥉"; else -> "${i + 1}" },
                        modifier = Modifier.width(32.dp),
                        fontWeight = FontWeight.Bold,
                    )
                    Avatar(r.profileEmoji, r.displayName, 32, r.profilePhotoPath)
                    Spacer(Modifier.width(10.dp))
                    Text(
                        if (entry.isMe) "${r.displayName} (you)" else r.displayName,
                        modifier = Modifier.weight(1f),
                        fontWeight = if (entry.isMe) FontWeight.Bold else FontWeight.Normal,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        when {
                            period.isOunces -> Volume.total(entry.value, metric)
                            period.isStreak -> "${entry.value.toInt()}d"
                            else -> entry.value.toInt().toString()
                        },
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.primary,
                    )
                }
            }
        }
    }
}

// Feed

private fun androidx.compose.foundation.lazy.LazyListScope.feed(
    vm: SocialViewModel,
    metric: Boolean,
    open: (String, PublicProfile?) -> Unit,
    scope: FeedScope,
    onScope: (FeedScope) -> Unit,
    openPhoto: (FeedItem) -> Unit,
) {
    item {
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
            FeedScope.entries.forEachIndexed { i, s ->
                SegmentedButton(
                    selected = scope == s,
                    onClick = { onScope(s) },
                    shape = SegmentedButtonDefaults.itemShape(i, FeedScope.entries.size),
                ) { Text(s.label) }
            }
        }
    }
    if (scope == FeedScope.GLOBAL) {
        globalGrid(vm, openPhoto)
        return
    }
    item {
        val items by vm.feed.collectAsState()
        if (items.isEmpty()) {
            SectionCard {
                Text(
                    "Nothing here yet. Drinks, badges and streak milestones from you and your friends show up here.",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
    item {
        val items by vm.feed.collectAsState()
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items.forEach { FeedCard(it, vm, metric, open) }
        }
    }
}

@Composable
private fun FeedCard(item: FeedItem, vm: SocialViewModel, metric: Boolean, open: (String, PublicProfile?) -> Unit) {
    var menu by remember { mutableStateOf(false) }
    var reporting by remember { mutableStateOf(false) }
    var blocking by remember { mutableStateOf(false) }
    SectionCard {
        Row(verticalAlignment = Alignment.Top) {
            Box(Modifier.clickable(enabled = !item.isMine) { open(item.userId, null) }) {
                Avatar(item.authorEmoji, item.authorName, 40, item.authorPhotoPath)
            }
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(feedTitle(item), fontWeight = FontWeight.SemiBold)
                feedSubtitle(item, metric)?.let {
                    Text(it, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
                }
                item.payload.str("drinkNote")?.let {
                    Spacer(Modifier.size(4.dp))
                    Text("“$it”", style = MaterialTheme.typography.bodyMedium)
                }
                Text(ago(item.createdAt), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Box {
                IconButton(onClick = { menu = true }) { Icon(Icons.Filled.MoreVert, "More") }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    if (item.isMine) {
                        DropdownMenuItem(text = { Text("Delete post") }, onClick = { menu = false; vm.deletePost(item) })
                    } else {
                        DropdownMenuItem(text = { Text("View profile") }, onClick = { menu = false; open(item.userId, null) })
                        DropdownMenuItem(text = { Text("Report") }, onClick = { menu = false; reporting = true })
                        DropdownMenuItem(text = { Text("Block ${item.authorName}") }, onClick = { menu = false; blocking = true })
                    }
                }
            }
        }
        item.photoPath?.let { path ->
            Spacer(Modifier.size(8.dp))
            RemotePhoto(path, vm, Modifier.fillMaxWidth().aspectRatio(1f).clip(RoundedCornerShape(12.dp)))
        }
        ReactionRow(item, vm)
    }
    if (blocking) {
        BlockConfirm(item.authorName, onConfirm = { vm.blockUser(item.userId, item.authorName) }, onDismiss = { blocking = false })
    }
    if (reporting) {
        AlertDialog(
            onDismissRequest = { reporting = false },
            title = { Text("Report post") },
            text = {
                Column {
                    ReportReason.entries.forEach { r ->
                        Text(
                            r.label,
                            Modifier.fillMaxWidth().clickable { vm.report(item, r); reporting = false }.padding(vertical = 12.dp),
                        )
                    }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton(onClick = { reporting = false }) { Text("Cancel") } },
        )
    }
}

private fun kotlinx.serialization.json.JsonObject.str(key: String): String? =
    (this[key] as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }

private fun kotlinx.serialization.json.JsonObject.int(key: String): Int? = (this[key] as? JsonPrimitive)?.intOrNull

private val FeedItem.isStray: Boolean
    get() = (payload[RegularCokeShame.PAYLOAD_KEY] as? JsonPrimitive)?.contentOrNull == "true"

private fun feedTitle(item: FeedItem): String {
    val name = if (item.isMine) "You" else item.authorName
    return when (item.type) {
        "badgeUnlock" -> "$name earned a badge"
        "streakMilestone" -> item.payload.int("streakDays")?.let { "$name hit a $it-day streak 🔥" } ?: "$name is on a streak"
        else -> if (item.isStray) "$name strayed" else "$name logged a drink"
    }
}

private fun feedSubtitle(item: FeedItem, metric: Boolean): String? = when (item.type) {
    "badgeUnlock" -> item.payload.str("badgeTitle")
    "streakMilestone" -> item.payload.str("streakMessage")
    else -> {
        val type = DrinkType.fromRaw(item.payload.str("drinkType"))
        val ounces = (item.payload["drinkOunces"] as? JsonPrimitive)?.contentOrNull?.toDoubleOrNull()
        listOfNotNull(
            if (item.isStray) "Regular Coke" else item.payload.str("drinkBrand")?.takeIf { it != "Diet Coke" },
            type?.displayName,
            ounces?.let { Volume.total(it, metric) },
        ).joinToString(" · ").ifEmpty { null }
    }
}

private fun ago(t: Instant): String {
    val d = Duration.between(t, Instant.now())
    return when {
        d.toMinutes() < 1 -> "just now"
        d.toMinutes() < 60 -> "${d.toMinutes()}m ago"
        d.toHours() < 24 -> "${d.toHours()}h ago"
        d.toDays() < 7 -> "${d.toDays()}d ago"
        else -> "${d.toDays() / 7}w ago"
    }
}

// Friends

private fun androidx.compose.foundation.lazy.LazyListScope.friends(
    vm: SocialViewModel,
    me: LocalProfile,
    onAdd: () -> Unit,
    open: (String, PublicProfile?) -> Unit,
) {
    item {
        val requests by vm.requests.collectAsState()
        val incoming = requests.filter { it.incoming }
        val outgoing = requests.filter { !it.incoming }
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (incoming.isNotEmpty()) {
                SectionCard {
                    Text("Friend requests", fontWeight = FontWeight.Bold)
                    incoming.forEach { r ->
                        PersonRow(r.profile, onClick = { open(r.profile.id, r.profile) }) {
                            IconButton(onClick = { vm.accept(r.connectionId) }) { Icon(Icons.Filled.Check, "Accept", tint = MaterialTheme.colorScheme.primary) }
                            IconButton(onClick = { vm.remove(r.connectionId) }) { Icon(Icons.Filled.Close, "Decline") }
                        }
                    }
                }
            }
            if (outgoing.isNotEmpty()) {
                SectionCard {
                    Text("Sent", fontWeight = FontWeight.Bold)
                    outgoing.forEach { r ->
                        PersonRow(r.profile, subtitle = "Waiting for them to accept", onClick = { open(r.profile.id, r.profile) }) {
                            TextButton(onClick = { vm.remove(r.connectionId) }) { Text("Cancel") }
                        }
                    }
                }
            }
        }
    }
    item {
        val friends by vm.friends.collectAsState()
        SectionCard {
            Text("Friends (${friends.size})", fontWeight = FontWeight.Bold)
            if (friends.isEmpty()) {
                // Lead with inviting: most of your people don't have the app yet.
                val context = LocalContext.current
                Column(Modifier.fillMaxWidth().padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("👯", fontSize = 40.sp)
                    Text("FridgeCig is better with friends", fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleMedium)
                    Spacer(Modifier.size(4.dp))
                    Text(
                        "Invite your Diet Coke people to compare streaks, race on the leaderboard and react to each other's drinks. Works on Android and iPhone.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    )
                    Spacer(Modifier.size(12.dp))
                    Button(onClick = { shareInvite(context, me, "emptyFriends") }, modifier = Modifier.fillMaxWidth()) {
                        Icon(Icons.Filled.Share, null)
                        Spacer(Modifier.width(8.dp))
                        Text("Invite Friends")
                    }
                    TextButton(onClick = onAdd) { Text("I have a friend code") }
                    Text(
                        "🏅 Add 3 friends to earn the Fridge Pack badge",
                        style = MaterialTheme.typography.labelMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            friends.forEach { f ->
                var menu by remember { mutableStateOf(false) }
                var blocking by remember { mutableStateOf(false) }
                if (blocking) BlockConfirm(f.profile.displayName, onConfirm = { vm.block(f.connectionId) }, onDismiss = { blocking = false })
                PersonRow(
                    f.profile,
                    subtitle = "${f.profile.currentStreak}-day streak · ${f.profile.weeklyDrinks} this week",
                    onClick = { open(f.profile.id, f.profile) },
                ) {
                    Box {
                        IconButton(onClick = { menu = true }) { Icon(Icons.Filled.MoreVert, "More") }
                        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            DropdownMenuItem(text = { Text("Remove friend") }, onClick = { menu = false; vm.remove(f.connectionId) })
                            DropdownMenuItem(text = { Text("Block") }, onClick = { menu = false; blocking = true })
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PersonRow(
    p: PublicProfile,
    subtitle: String? = null,
    onClick: (() -> Unit)? = null,
    trailing: @Composable () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Avatar(p.profileEmoji, p.displayName, 36, p.profilePhotoPath)
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(p.displayName, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            subtitle?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
        trailing()
    }
}

// Dialogs

@Composable
private fun AddFriendDialog(vm: SocialViewModel, initialCode: String? = null, onDismiss: () -> Unit) {
    var code by remember { mutableStateOf(initialCode.orEmpty()) }
    var found by remember { mutableStateOf<PublicProfile?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var sent by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(initialCode) {
        if (initialCode == null) return@LaunchedEffect
        busy = true
        found = vm.find(initialCode)
        if (found == null) message = "No one found with that code."
        busy = false
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Add a friend") },
        text = {
            Column {
                OutlinedTextField(
                    value = code,
                    onValueChange = { code = it.filter { c -> c.isLetterOrDigit() || c == '_' || c == '@' }.take(21); found = null; message = null },
                    label = { Text("Friend code or @username") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                found?.let { p ->
                    Spacer(Modifier.size(8.dp))
                    PersonRow(p, subtitle = listOfNotNull(p.username?.let { "@$it" }, if (p.platform == "ios") "On iPhone" else "On Android").joinToString(" · ")) {}
                }
                message?.let {
                    Spacer(Modifier.size(8.dp))
                    Text(it, color = if (sent) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error)
                }
            }
        },
        confirmButton = {
            val target = found
            when {
                sent -> TextButton(onClick = onDismiss) { Text("Done") }
                target == null -> TextButton(
                    enabled = code.removePrefix("@").length >= 3 && !busy,
                    onClick = {
                        busy = true
                        scope.launch {
                            found = vm.find(code)
                            if (found == null) message = "No one found with that code or username."
                            busy = false
                        }
                    },
                ) { Text("Find") }
                else -> TextButton(
                    enabled = !busy,
                    onClick = {
                        busy = true
                        scope.launch {
                            val err = vm.sendRequest(target)
                            sent = err == null
                            message = err ?: "Request sent to ${target.displayName}."
                            busy = false
                        }
                    },
                ) { Text("Send Request") }
            }
        },
        dismissButton = { if (!sent) TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

@Composable
private fun SocialSettingsDialog(vm: SocialViewModel, me: LocalProfile, onDismiss: () -> Unit) {
    var name by remember { mutableStateOf(me.displayName) }
    var emoji by remember { mutableStateOf(me.emoji) }
    var isPublic by remember { mutableStateOf(me.isPublic) }
    var badges by remember { mutableStateOf(me.shareBadges) }
    var streaks by remember { mutableStateOf(me.shareStreaks) }
    var drinks by remember { mutableStateOf(me.shareDrinks) }
    var globalPhotos by remember { mutableStateOf(me.sharePhotosGlobally) }
    var username by remember { mutableStateOf(me.username.orEmpty()) }
    var usernameError by remember { mutableStateOf<String?>(null) }
    var photoBusy by remember { mutableStateOf(false) }
    var photoError by remember { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val pickPhoto = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia(),
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        photoBusy = true
        scope.launch {
            val jpeg = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { squareAvatarJpeg(context, uri) }
            photoError = if (jpeg == null) "Couldn't read that photo." else vm.setProfilePhoto(jpeg)
            photoBusy = false
        }
    }
    val current by vm.profile.collectAsState()

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Profile & sharing") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(40) },
                    label = { Text("Display name") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                OutlinedTextField(
                    value = username,
                    onValueChange = { username = it.lowercase().filter { c -> c in 'a'..'z' || c.isDigit() || c == '_' }.take(20); usernameError = null },
                    label = { Text("Username (optional)") },
                    prefix = { Text("@") },
                    supportingText = { Text(usernameError ?: "Friends can find you by it. 3–20 letters, numbers or _.") },
                    isError = usernameError != null,
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(emoji, name.ifBlank { "?" }, 48, current?.photoPath)
                    Spacer(Modifier.width(12.dp))
                    TextButton(enabled = !photoBusy, onClick = {
                        pickPhoto.launch(androidx.activity.result.PickVisualMediaRequest(
                            androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageOnly))
                    }) { Text(if (current?.photoPath == null) "Add photo" else "Change photo") }
                    if (current?.photoPath != null) {
                        TextButton(enabled = !photoBusy, onClick = {
                            photoBusy = true
                            scope.launch { photoError = vm.setProfilePhoto(null); photoBusy = false }
                        }) { Text("Remove") }
                    }
                }
                photoError?.let { Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall) }
                Text("Your photo is public: anyone who sees your profile can see it.", style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.size(4.dp))
                EmojiPicker(emoji) { emoji = it }
                Spacer(Modifier.size(4.dp))
                ToggleRow("Public profile (findable by code, on the Global leaderboard)", isPublic) { isPublic = it }
                ToggleRow("Share badges with friends", badges) { badges = it }
                ToggleRow("Share streak milestones", streaks) { streaks = it }
                ToggleRow("Share drinks I log", drinks) { drinks = it }
                ToggleRow("Share drink photos to Global (everyone on FridgeCig)", globalPhotos) { globalPhotos = it }
                val blocked by vm.blocked.collectAsState()
                if (blocked.isNotEmpty()) {
                    Spacer(Modifier.size(8.dp))
                    Text("Blocked", fontWeight = FontWeight.Bold)
                    blocked.forEach { b ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text(b.displayName, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                            TextButton(onClick = { vm.unblock(b) }) { Text("Unblock") }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = name.isNotBlank() && !saving,
                onClick = {
                    saving = true
                    scope.launch {
                        val err = vm.setUsername(username.ifBlank { null })
                        saving = false
                        if (err != null) { usernameError = err; return@launch }
                    vm.updateProfile {
                        it.copy(
                            displayName = name.trim(),
                            emoji = emoji,
                            isPublic = isPublic,
                            shareBadges = badges,
                            shareStreaks = streaks,
                            shareDrinks = drinks,
                            sharePhotosGlobally = globalPhotos,
                        )
                    }
                    onDismiss()
                    }
                },
            ) { Text("Save") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

@Composable
private fun ToggleRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

@Composable
private fun BlockConfirm(name: String, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Block $name?") },
        text = { Text("You won't see each other's posts or appear on each other's leaderboards, and they'll be removed from your friends. You can unblock in Profile & sharing.") },
        confirmButton = {
            TextButton(onClick = { onConfirm(); onDismiss() }) { Text("Block", color = MaterialTheme.colorScheme.error) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

/** Someone's profile, from a leaderboard, the feed or the friends list. */
@Composable
private fun ProfileDialog(userId: String, seed: PublicProfile?, vm: SocialViewModel, metric: Boolean, onDismiss: () -> Unit) {
    var profile by remember(userId) { mutableStateOf(seed) }
    var loading by remember(userId) { mutableStateOf(seed == null) }
    var message by remember(userId) { mutableStateOf<String?>(null) }
    var blocking by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    // Re-read the connection whenever friends or requests change.
    val friends by vm.friends.collectAsState()
    val requests by vm.requests.collectAsState()
    val connection = remember(userId, friends, requests) { vm.connection(userId) }
    val isMe = userId == vm.myId

    LaunchedEffect(userId) {
        vm.profile(userId)?.let { profile = it }
        loading = false
    }

    val p = profile
    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (p != null) Avatar(p.profileEmoji, p.displayName, 44, p.profilePhotoPath)
                Spacer(Modifier.width(12.dp))
                Column {
                    Text(p?.displayName ?: if (loading) "Loading…" else "Profile unavailable", maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (p != null) {
                        Text(
                            if (p.isIPhone) "On iPhone" else "On Android",
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (p == null && !loading) {
                    Text("This profile is private or no longer available.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (p != null) {
                    Row(Modifier.fillMaxWidth()) {
                        ProfileStat("🔥", "${p.currentStreak}d", "Streak", Modifier.weight(1f))
                        ProfileStat("📅", "${p.weeklyDrinks}", "This week", Modifier.weight(1f))
                        ProfileStat("🗓️", "${p.monthlyDrinks}", "This month", Modifier.weight(1f))
                    }
                    Row(Modifier.fillMaxWidth()) {
                        ProfileStat("🥤", "${p.allTimeDrinks}", "All time", Modifier.weight(1f))
                        ProfileStat("💧", Volume.total(p.allTimeOunces, metric), "Volume", Modifier.weight(1f))
                        ProfileStat("🏅", "${p.earnedBadgeIds.size}", "Badges", Modifier.weight(1f))
                    }
                }
                message?.let { Text(it, color = MaterialTheme.colorScheme.primary) }
                if (p != null && !isMe) {
                    val me = vm.myId
                    when {
                        connection == null -> FilledTonalButton(
                            onClick = { scope.launch { message = vm.sendRequest(p) ?: "Request sent to ${p.displayName}." } },
                            modifier = Modifier.fillMaxWidth(),
                        ) { Text("Add Friend") }
                        connection.status == "accepted" -> Text("Friends", fontWeight = FontWeight.SemiBold)
                        connection.status == "pending" && connection.targetId == me -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            FilledTonalButton(onClick = { vm.accept(connection.id) }) { Text("Accept") }
                            TextButton(onClick = { vm.remove(connection.id) }) { Text("Decline") }
                        }
                        connection.status == "pending" -> Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("Request sent", modifier = Modifier.weight(1f), color = MaterialTheme.colorScheme.onSurfaceVariant)
                            TextButton(onClick = { vm.remove(connection.id) }) { Text("Cancel") }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Close") } },
        dismissButton = {
            if (p != null && !isMe) {
                Row {
                    if (connection?.status == "accepted") {
                        TextButton(onClick = { vm.remove(connection.id); onDismiss() }) { Text("Remove") }
                    }
                    TextButton(onClick = { blocking = true }) { Text("Block", color = MaterialTheme.colorScheme.error) }
                }
            }
        },
    )
    if (blocking && p != null) {
        BlockConfirm(p.displayName, onConfirm = { vm.blockUser(p.id, p.displayName); onDismiss() }, onDismiss = { blocking = false })
    }
}

@Composable
private fun ProfileStat(icon: String, value: String, label: String, modifier: Modifier = Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(icon)
        Text(value, fontWeight = FontWeight.Bold, maxLines = 1)
        Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** Same invite as iPhone: the code, plus a web page that works without the app installed. */
private fun inviteText(me: LocalProfile): String {
    val url = android.net.Uri.parse("https://brevinb.github.io/FridgeCig-Legal/add/").buildUpon()
        .appendQueryParameter("c", me.friendCode)
        .appendQueryParameter("n", me.displayName.take(40))
        .build()
    return "Add me on FridgeCig 🥤 My friend code is ${me.friendCode}\n$url"
}

private fun shareInvite(context: android.content.Context, me: LocalProfile, source: String) {
    Telemetry.inviteShared(source)
    val send = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_TEXT, inviteText(me))
    }
    context.startActivity(Intent.createChooser(send, "Invite friends"))
}

/** Tap: pick a reaction (tap yours again to take it back). Own posts: who reacted. */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun ReactionRow(item: FeedItem, vm: SocialViewModel) {
    var picking by remember { mutableStateOf(false) }
    var showingWho by remember { mutableStateOf(false) }
    val mine = item.myReaction
    Box {
        Row(
            Modifier
                .clip(CircleShape)
                .background(
                    if (mine != null) MaterialTheme.colorScheme.primaryContainer
                    else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.6f),
                )
                .combinedClickable(
                    onClick = {
                        if (item.isMine) { if (item.cheers > 0) showingWho = true }
                        else picking = true
                    },
                    onLongClick = { if (item.cheers > 0) showingWho = true },
                    onClickLabel = if (item.isMine) "See who reacted" else "React",
                    onLongClickLabel = "See who reacted",
                )
                .padding(horizontal = 14.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val summary = item.topReactions.take(3).joinToString("") { it.emoji }
            Text(
                when {
                    mine != null -> mine.emoji + item.topReactions.filter { it != mine }.take(2).joinToString("") { it.emoji }
                    summary.isNotEmpty() -> summary
                    else -> "👏"
                },
            )
            if (item.cheers > 0) {
                Spacer(Modifier.width(6.dp))
                Text("${item.cheers}", style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold)
            }
        }
        DropdownMenu(expanded = picking, onDismissRequest = { picking = false }) {
            Row(Modifier.padding(horizontal = 8.dp)) {
                Reaction.entries.forEach { r ->
                    TextButton(
                        onClick = { picking = false; vm.react(item, if (r == mine) null else r) },
                        contentPadding = PaddingValues(horizontal = 6.dp, vertical = 4.dp),
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text(r.emoji, fontSize = if (r == mine) 28.sp else 24.sp)
                            Text(
                                r.label,
                                style = MaterialTheme.typography.labelSmall,
                                fontWeight = if (r == mine) FontWeight.Bold else FontWeight.Normal,
                                color = if (r == mine) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                            )
                        }
                    }
                }
            }
        }
    }
    if (showingWho) {
        AlertDialog(
            onDismissRequest = { showingWho = false },
            title = { Text("Reactions") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    item.reactions.forEach { (uid, r) ->
                        val who = vm.person(uid)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Avatar(who?.second, who?.first ?: "?", 32)
                            Spacer(Modifier.width(10.dp))
                            Text(who?.first ?: "FridgeCig user", modifier = Modifier.weight(1f))
                            Text(r.emoji, fontSize = 20.sp)
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { showingWho = false }) { Text("Done") } },
        )
    }
}

@Composable
private fun InboxDialog(vm: SocialViewModel, onOpenFriends: () -> Unit, onOpenPost: (FeedItem) -> Unit, onDismiss: () -> Unit) {
    val entries by vm.inbox.collectAsState()
    LaunchedEffect(Unit) { Telemetry.inboxOpened(vm.inbox.value.count { it.unread }) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Notifications") },
        text = {
            if (entries.isEmpty()) {
                Text("When friends react to your posts or send you a request, it shows up here.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            } else {
                Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    entries.take(100).forEach { e ->
                        Row(
                            Modifier.fillMaxWidth().clickable {
                                onDismiss()
                                if (e.reaction == null) onOpenFriends() else e.post?.let(onOpenPost)
                            },
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Box {
                                Avatar(e.emoji, e.name, 40)
                                e.reaction?.let { Text(it.emoji, fontSize = 14.sp, modifier = Modifier.align(Alignment.BottomEnd)) }
                            }
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    when (val r = e.reaction) {
                                        null -> "${e.name} sent you a friend request"
                                        Reaction.CHEERS -> "${e.name} cheered ${e.postTitle}"
                                        else -> "${e.name} reacted ${r.emoji} to ${e.postTitle}"
                                    },
                                    fontWeight = if (e.unread) FontWeight.SemiBold else FontWeight.Normal,
                                )
                                if (e.reaction != null) {
                                    Text(ago(e.date), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                            e.post?.photoPath?.let { path ->
                                Spacer(Modifier.width(8.dp))
                                RemotePhoto(path, vm, Modifier.size(44.dp).clip(RoundedCornerShape(8.dp)))
                                Spacer(Modifier.width(8.dp))
                            }
                            if (e.unread) Box(Modifier.size(8.dp).background(MaterialTheme.colorScheme.primary, CircleShape))
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
    )
}

// Global photos

/** Everyone's Global photos, two to a row. */
private fun androidx.compose.foundation.lazy.LazyListScope.globalGrid(vm: SocialViewModel, openPhoto: (FeedItem) -> Unit) {
    item {
        val items by vm.global.collectAsState()
        if (items.isEmpty()) {
            SectionCard {
                Text(
                    "No Global photos yet. Add a photo when you log a drink and it shows up here for everyone on FridgeCig, iPhone too.",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
    item {
        val items by vm.global.collectAsState()
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items.chunked(2).forEach { pair ->
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    pair.forEach { GlobalTile(it, vm, Modifier.weight(1f)) { Telemetry.globalPhotoOpened(items.indexOf(it)); openPhoto(it) } }
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}

@Composable
private fun GlobalTile(item: FeedItem, vm: SocialViewModel, modifier: Modifier, onClick: () -> Unit) {
    Box(modifier.aspectRatio(0.8f).clip(RoundedCornerShape(14.dp)).clickable(onClick = onClick)) {
        item.photoPath?.let { RemotePhoto(it, vm, Modifier.fillMaxSize()) }
        if (item.isStray) {
            Text(
                RegularCokeShame.FEED_BADGE, color = Color.White, fontWeight = FontWeight.Bold,
                style = MaterialTheme.typography.labelSmall,
                modifier = Modifier.align(Alignment.TopStart).padding(8.dp)
                    .background(Color.Black.copy(alpha = 0.6f), RoundedCornerShape(50))
                    .padding(horizontal = 8.dp, vertical = 4.dp),
            )
        }
        Row(
            Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .background(Color.Black.copy(alpha = 0.45f))
                .padding(horizontal = 8.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(item.authorName, color = Color.White, style = MaterialTheme.typography.labelLarge, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            if (item.cheers > 0) {
                Text(item.topReactions.take(2).joinToString("") { it.emoji } + " ${item.cheers}", color = Color.White, style = MaterialTheme.typography.labelMedium)
            }
        }
    }
}

/** A photo from Supabase storage, loading in place. */
@Composable
private fun RemotePhoto(path: String, vm: SocialViewModel, modifier: Modifier) {
    val bitmap by produceState<android.graphics.Bitmap?>(null, path) { value = vm.photo(path) }
    Box(modifier.background(MaterialTheme.colorScheme.surfaceVariant), contentAlignment = Alignment.Center) {
        val b = bitmap
        if (b != null) {
            Image(b.asImageBitmap(), contentDescription = "Drink photo", contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        } else {
            CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp)
        }
    }
}

/** A Global photo full screen: double-tap to cheer, react, report or block. */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun GlobalPhotoDialog(item: FeedItem, vm: SocialViewModel, metric: Boolean, open: (String, PublicProfile?) -> Unit, onDismiss: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    var reporting by remember { mutableStateOf(false) }
    var blocking by remember { mutableStateOf(false) }
    androidx.compose.ui.window.Dialog(
        onDismissRequest = onDismiss,
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = onDismiss) { Icon(Icons.Filled.Close, "Close") }
                    Spacer(Modifier.weight(1f))
                    Box {
                        IconButton(onClick = { menu = true }) { Icon(Icons.Filled.MoreVert, "More") }
                        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            if (item.isMine) {
                                DropdownMenuItem(text = { Text("Delete post") }, onClick = { menu = false; vm.deletePost(item); onDismiss() })
                            } else {
                                DropdownMenuItem(text = { Text("Report") }, onClick = { menu = false; reporting = true })
                                DropdownMenuItem(text = { Text("Block ${item.authorName}") }, onClick = { menu = false; blocking = true })
                            }
                        }
                    }
                }
                item.photoPath?.let { path ->
                    RemotePhoto(
                        path, vm,
                        Modifier
                            .fillMaxWidth()
                            .aspectRatio(0.8f)
                            .clip(RoundedCornerShape(16.dp))
                            .combinedClickable(
                                onClick = {},
                                onDoubleClick = { if (!item.isMine && item.myReaction == null) vm.react(item, Reaction.CHEERS) },
                            ),
                    )
                }
                Spacer(Modifier.size(12.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.clickable(enabled = !item.isMine) { open(item.userId, null) }) { Avatar(item.authorEmoji, item.authorName, 44, item.authorPhotoPath) }
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(item.authorName, fontWeight = FontWeight.Bold)
                        Text(
                            listOfNotNull(feedSubtitle(item, metric), ago(item.createdAt)).joinToString(" · "),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                if (item.isStray) {
                    Column(
                        Modifier.padding(top = 12.dp).fillMaxWidth()
                            .background(MaterialTheme.colorScheme.surfaceVariant, RoundedCornerShape(12.dp))
                            .padding(12.dp),
                    ) {
                        Text("That's a Regular Coke.", fontWeight = FontWeight.SemiBold)
                        Text(RegularCokeShame.verdict(item.id), style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                item.payload.str("drinkNote")?.let {
                    Spacer(Modifier.size(8.dp))
                    Text("“$it”")
                }
                Spacer(Modifier.size(8.dp))
                ReactionRow(item, vm)
                if (!item.isMine) {
                    Text(
                        "Double-tap the photo to cheer",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(top = 8.dp),
                    )
                }
            }
        }
    }
    if (blocking) {
        BlockConfirm(item.authorName, onConfirm = { vm.blockUser(item.userId, item.authorName); onDismiss() }, onDismiss = { blocking = false })
    }
    if (reporting) {
        AlertDialog(
            onDismissRequest = { reporting = false },
            title = { Text("Report photo") },
            text = {
                Column {
                    Text("It comes off the Global feed right away while we take a look.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    ReportReason.entries.forEach { r ->
                        Text(
                            r.label,
                            Modifier.fillMaxWidth().clickable { vm.report(item, r); reporting = false; onDismiss() }.padding(vertical = 12.dp),
                        )
                    }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton(onClick = { reporting = false }) { Text("Cancel") } },
        )
    }
}

/** A picked photo as a 512 px square JPEG for the profile-photos bucket. */
private fun squareAvatarJpeg(context: android.content.Context, uri: android.net.Uri): ByteArray? = runCatching {
    val resolver = context.contentResolver
    val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
    resolver.openInputStream(uri)?.use { android.graphics.BitmapFactory.decodeStream(it, null, bounds) }
    var sample = 1
    while (minOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= 512) sample *= 2
    val raw = resolver.openInputStream(uri)?.use {
        android.graphics.BitmapFactory.decodeStream(it, null, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample })
    } ?: return null
    // Respect the photo's rotation.
    val rotation = resolver.openInputStream(uri)?.use {
        when (android.media.ExifInterface(it).getAttributeInt(
            android.media.ExifInterface.TAG_ORIENTATION, android.media.ExifInterface.ORIENTATION_NORMAL)) {
            android.media.ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            android.media.ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            android.media.ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> 0f
        }
    } ?: 0f
    val side = minOf(raw.width, raw.height)
    val matrix = android.graphics.Matrix().apply {
        val scale = 512f / side
        postScale(scale, scale)
        postRotate(rotation)
    }
    val square = android.graphics.Bitmap.createBitmap(raw, (raw.width - side) / 2, (raw.height - side) / 2, side, side, matrix, true)
    java.io.ByteArrayOutputStream().use { out ->
        square.compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, out)
        out.toByteArray()
    }
}.getOrNull()
