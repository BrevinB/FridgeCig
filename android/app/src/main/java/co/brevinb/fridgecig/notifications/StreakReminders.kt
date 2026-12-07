package co.brevinb.fridgecig.notifications

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import co.brevinb.fridgecig.MainActivity
import co.brevinb.fridgecig.R
import co.brevinb.fridgecig.data.Settings
import co.brevinb.fridgecig.logic.Streaks
import co.brevinb.fridgecig.model.DrinkEntry
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/**
 * One evening nudge when there's a streak at risk and nothing logged today.
 * Like iOS, it's planned one-shot and re-planned after every change, so logging
 * cancels today's reminder.
 */
class StreakReminders(private val context: Context) {

    fun createChannel() {
        val channel = NotificationChannel(CHANNEL_ID, "Streak reminders", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "A nudge in the evening when your streak is about to end"
        }
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    fun reschedule(entries: List<DrinkEntry>, settings: Settings) {
        val alarm = context.getSystemService(AlarmManager::class.java)
        val pending = pendingIntent(0)
        alarm.cancel(pending)
        if (!settings.reminderEnabled) return

        val today = LocalDate.now()
        val loggedToday = entries.any { it.day() == today }
        val atRisk = Streaks.streakThroughYesterday(entries, settings.usedFreezeDates, today)
        val time = LocalTime.of(settings.reminderMinuteOfDay / 60, settings.reminderMinuteOfDay % 60)
        // Tonight if today still needs a log, otherwise tomorrow night (the streak will include today).
        val day = if (!loggedToday && atRisk > 0 && LocalTime.now().isBefore(time)) today else today.plusDays(1)
        val streakForMessage = if (day == today) atRisk else Streaks.streakDays(entries, settings.usedFreezeDates, today)
        if (streakForMessage <= 0) return

        val triggerAt = day.atTime(time).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent(streakForMessage))
    }

    private fun pendingIntent(streak: Int): PendingIntent {
        val intent = Intent(context, StreakReminderReceiver::class.java).putExtra(EXTRA_STREAK, streak)
        return PendingIntent.getBroadcast(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    companion object {
        const val CHANNEL_ID = "streak_reminders"
        const val EXTRA_STREAK = "streak"
    }
}

class StreakReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val streak = intent.getIntExtra(StreakReminders.EXTRA_STREAK, 0)
        if (streak <= 0) return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return

        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = NotificationCompat.Builder(context, StreakReminders.CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_can)
            .setContentTitle("Your $streak-day streak is on the line")
            .setContentText("Log today's first drink before midnight to keep it going.")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        NotificationManagerCompat.from(context).notify(1, notification)
    }
}
