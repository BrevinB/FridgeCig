package co.brevinb.fridgecig.ui.social

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Leaderboard
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.material.icons.filled.Public
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.SectionCard

/**
 * Friends, leaderboards and the global feed arrive with the shared Supabase
 * backend (see docs/android/README.md). Until then this explains what's coming
 * instead of showing an empty list.
 */
@Composable
fun SocialScreen(state: UiState) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text("Social", style = MaterialTheme.typography.headlineLarge, modifier = Modifier.padding(top = 8.dp))
        SectionCard {
            Text("Coming soon to Android", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            Spacer(Modifier.size(6.dp))
            Text(
                "Friends, leaderboards and the global feed are on the way, and they'll work with friends on iPhone too. " +
                    "Your drinks, streaks and badges are already counting toward them.",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Feature(Icons.Filled.PersonAdd, "Add friends", "Share your friend code and follow each other's streaks.")
        Feature(Icons.Filled.Leaderboard, "Leaderboards", "Weekly, monthly and all-time rankings among friends.")
        Feature(Icons.Filled.Public, "Global feed", "See what everyone's sipping, photos and special editions included.")
        SectionCard {
            Text("Your numbers so far", fontWeight = FontWeight.Bold)
            Spacer(Modifier.size(6.dp))
            Text("${state.stats.weekCount} this week · ${state.stats.monthCount} this month · ${state.stats.allTimeCount} all time · ${state.streak}-day streak",
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun Feature(icon: ImageVector, title: String, body: String) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 4.dp)) {
        Icon(icon, null, Modifier.size(28.dp), tint = MaterialTheme.colorScheme.primary)
        Spacer(Modifier.width(14.dp))
        Column {
            Text(title, fontWeight = FontWeight.SemiBold)
            Text(body, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}
