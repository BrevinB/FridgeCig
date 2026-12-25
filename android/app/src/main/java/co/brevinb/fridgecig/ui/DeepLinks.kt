package co.brevinb.fridgecig.ui

import android.net.Uri
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * Links into the app, matching iOS DeepLinkHandler:
 * fridgecig://friend/CODE, add, stats, badges, states, paywall, guide, and the
 * https invite page (https://brevinb.github.io/FridgeCig-Legal/add/?c=CODE).
 */
object DeepLinks {
    enum class Target { ADD_DRINK, STATS, BADGES, STATE_CANS, PAYWALL, GUIDE, SOCIAL }

    /** Where to go next; the root clears it once handled. */
    val pending = MutableStateFlow<Target?>(null)

    /** A friend code to look up; Social clears it once the add-friend dialog opens. */
    val friendCode = MutableStateFlow<String?>(null)

    private const val INVITE_HOST = "brevinb.github.io"
    private const val INVITE_PATH = "/FridgeCig-Legal/add"

    fun handle(uri: Uri?): Boolean {
        uri ?: return false
        return when (uri.scheme) {
            "fridgecig" -> handleScheme(uri)
            "https", "http" -> handleWeb(uri)
            else -> false
        }
    }

    private fun handleScheme(uri: Uri): Boolean {
        val target = when (uri.host) {
            "friend" -> return openFriend(uri.pathSegments.firstOrNull())
            "add" -> Target.ADD_DRINK
            "stats" -> Target.STATS
            "badges" -> Target.BADGES
            "states" -> Target.STATE_CANS
            "paywall" -> Target.PAYWALL
            "guide" -> Target.GUIDE
            else -> return false
        }
        pending.value = target
        return true
    }

    private fun handleWeb(uri: Uri): Boolean {
        if (uri.host != INVITE_HOST || uri.path?.startsWith(INVITE_PATH) != true) return false
        return openFriend(uri.getQueryParameter("c"))
    }

    /** Friend codes are 8 letters/digits, same check as iOS. */
    fun cleanCode(raw: String?): String? =
        raw?.uppercase()?.filter { it.isLetterOrDigit() }?.takeIf { it.length == 8 }

    private fun openFriend(raw: String?): Boolean {
        val code = cleanCode(raw) ?: return false
        friendCode.value = code
        pending.value = Target.SOCIAL
        return true
    }
}
