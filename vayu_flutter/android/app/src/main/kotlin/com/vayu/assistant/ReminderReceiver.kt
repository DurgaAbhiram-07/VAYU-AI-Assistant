package com.vayu.assistant

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build

/** Local notification delivery for one-shot reminders. No reminder text on the lock screen. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            ReminderNotifications.restore(context)
            return
        }
        val key = intent.data?.lastPathSegment ?: return
        ReminderNotifications.deliver(context, key)
    }
}

object ReminderNotifications {
    private const val PREFS = "vayu_reminder_alarms"
    private const val CHANNEL = "vayu_reminders"
    private const val FIRE = "com.vayu.assistant.FIRE_REMINDER"
    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun prefix(owner: String) = "${Uri.encode(owner)}:"
    private fun key(owner: String, id: String) = "${prefix(owner)}${Uri.encode(id)}"
    private fun alarms(context: Context) = requireNotNull(context.getSystemService(AlarmManager::class.java))
    private fun notifications(context: Context) = requireNotNull(context.getSystemService(NotificationManager::class.java))

    private fun alarm(context: Context, key: String): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java)
            .setAction(FIRE)
            .setData(Uri.Builder().scheme("vayu-reminder").authority("alarm").appendPath(key).build())
        return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun allowed(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        val nm = notifications(context)
        if (Build.VERSION.SDK_INT >= 24 && !nm.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "V.A.Y.U reminders", NotificationManager.IMPORTANCE_DEFAULT))
            if (nm.getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE) return false
        }
        return true
    }

    fun schedule(context: Context, owner: String, id: String, at: Long): Boolean {
        if (owner.isBlank() || id.isBlank() || at <= System.currentTimeMillis() || !allowed(context)) return false
        val key = key(owner, id)
        return try {
            if (!prefs(context).edit().putLong(key, at).commit()) return false
            alarms(context).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm(context, key))
            true
        } catch (_: Exception) {
            cancelKey(context, key)
            false
        }
    }

    fun cancel(context: Context, owner: String, id: String) = cancelKey(context, key(owner, id))

    fun cancelOwner(context: Context, owner: String) {
        prefs(context).all.keys.filter { it.startsWith(prefix(owner)) }.forEach { cancelKey(context, it) }
        // Delivered notifications are generic; cancel all of V.A.Y.U.'s reminder channel entries
        // belonging to this owner without touching unrelated app notifications.
        notifications(context).activeNotifications.filter { it.tag?.startsWith(prefix(owner)) == true }
            .forEach { notifications(context).cancel(it.tag, it.id) }
    }

    private fun cancelKey(context: Context, key: String) {
        prefs(context).edit().remove(key).commit()
        alarms(context).cancel(alarm(context, key))
        notifications(context).cancel(key, 0)
    }

    fun restore(context: Context) {
        prefs(context).all.forEach { (key, value) ->
            if (value !is Long) return@forEach
            if (value <= System.currentTimeMillis()) deliver(context, key)
            else alarms(context).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, value, alarm(context, key))
        }
    }

    fun deliver(context: Context, key: String) {
        val at = prefs(context).getLong(key, 0)
        if (at == 0L || at > System.currentTimeMillis()) return
        // Consume before displaying. A cancelled or duplicate broadcast does nothing.
        if (!prefs(context).edit().remove(key).commit()) return
        if (!allowed(context)) return
        val nm = notifications(context)
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "V.A.Y.U reminders", NotificationManager.IMPORTANCE_DEFAULT))
        }
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java).putExtra("vayu_action", "reminders").addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
            else Notification.Builder(context)
        nm.notify(key, 0, builder
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("V.A.Y.U reminder")
            .setContentText("A saved reminder is due. Open V.A.Y.U to view it.")
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build())
    }
}
