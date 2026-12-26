package co.brevinb.fridgecig.ui.settings

import co.brevinb.fridgecig.Telemetry
import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.BuildConfig
import co.brevinb.fridgecig.model.AppTheme
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.VolumeUnit
import co.brevinb.fridgecig.ui.AppViewModel
import co.brevinb.fridgecig.ui.UiState
import co.brevinb.fridgecig.ui.components.ProPill
import co.brevinb.fridgecig.ui.components.SectionCard
import co.brevinb.fridgecig.ui.components.SectionHeader
import co.brevinb.fridgecig.ui.iconRes
import co.brevinb.fridgecig.ui.theme.composeColor
import co.brevinb.fridgecig.ui.theme.gradient
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(state: UiState, vm: AppViewModel, onShowPaywall: () -> Unit) {
    val context = LocalContext.current
    val s = state.settings
    var showTime by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }
    val notificationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        Telemetry.notificationPermissionResult(granted)
        if (granted) vm.setReminder(true, s.reminderMinuteOfDay)
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        SectionCard {
            SectionHeader("Your drink")
            BeverageBrand.loyal.forEach { b ->
                Row(Modifier.fillMaxWidth().clickable { vm.setBrand(b) }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(painterResource(b.iconRes), null, Modifier.size(28.dp), tint = b.composeColor())
                    Text(b.raw, Modifier.weight(1f).padding(start = 12.dp))
                    RadioButton(selected = s.defaultBrand == b, onClick = { vm.setBrand(b) })
                }
            }
        }

        SectionCard {
            SectionHeader("Units")
            VolumeUnit.entries.forEach { u ->
                Row(Modifier.fillMaxWidth().clickable { vm.setVolumeUnit(u) }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(u.title, Modifier.weight(1f))
                    RadioButton(selected = s.volumeUnit == u, onClick = { vm.setVolumeUnit(u) })
                }
            }
        }

        SectionCard {
            SectionHeader("Theme") { if (!state.isPremium) ProPill() }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                AppTheme.entries.forEach { t ->
                    val locked = t.isPremium && !state.isPremium
                    val selected = (if (state.isPremium) s.theme else AppTheme.CLASSIC) == t
                    Column(horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier.clickable { if (locked) { Telemetry.proGateTapped("themes"); onShowPaywall() } else vm.setTheme(t) }) {
                        Box(
                            Modifier.size(50.dp).clip(CircleShape).background(t.gradient())
                                .then(if (selected) Modifier.border(3.dp, MaterialTheme.colorScheme.onSurface, CircleShape) else Modifier),
                            contentAlignment = Alignment.Center,
                        ) {
                            if (locked) Icon(Icons.Filled.Lock, "Pro", tint = Color.White, modifier = Modifier.size(16.dp))
                            else if (selected) Icon(Icons.Filled.Check, null, tint = Color.White)
                        }
                        Spacer(Modifier.height(6.dp))
                        Text(t.displayName, style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }

        SectionCard {
            SectionHeader("Streak reminder")
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Remind me before my streak ends")
                    Text(
                        "Only when you haven't logged yet · " +
                            DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(LocalTime.of(s.reminderMinuteOfDay / 60, s.reminderMinuteOfDay % 60)),
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.clickable { showTime = true },
                    )
                }
                Switch(checked = s.reminderEnabled, onCheckedChange = { on ->
                    if (on && Build.VERSION.SDK_INT >= 33) notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
                    else vm.setReminder(on, s.reminderMinuteOfDay)
                })
            }
        }

        SectionCard {
            SectionHeader("About")
            Text("FridgeCig ${BuildConfig.VERSION_NAME}", fontWeight = FontWeight.SemiBold)
            Text("Your drink history stays on this device and in your Android backup.",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.height(8.dp))
            TextButton(onClick = {
                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/account/subscriptions")))
            }) { Text("Manage subscription") }
            TextButton(onClick = { confirmDelete = true }) { Text("Delete all my data", color = MaterialTheme.colorScheme.error) }
        }
    }

    if (showTime) {
        val picker = rememberTimePickerState(s.reminderMinuteOfDay / 60, s.reminderMinuteOfDay % 60)
        AlertDialog(
            onDismissRequest = { showTime = false },
            title = { Text("Reminder time") },
            text = { TimePicker(picker) },
            confirmButton = { TextButton(onClick = { vm.setReminder(s.reminderEnabled, picker.hour * 60 + picker.minute); showTime = false }) { Text("Set") } },
            dismissButton = { TextButton(onClick = { showTime = false }) { Text("Cancel") } },
        )
    }
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Delete all data?") },
            text = { Text("This removes every drink, photo, badge and setting from this device. It can't be undone.") },
            confirmButton = { TextButton(onClick = { vm.deleteAllData(); confirmDelete = false }) { Text("Delete everything", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Cancel") } },
        )
    }
}
