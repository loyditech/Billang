package com.appdev.billang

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
import org.json.JSONObject

internal object BillieReminders {
    const val CHANNEL = "billang/reminders"
    const val OPEN = "com.appdev.billang.OPEN_PAALALA"
    private const val ID = "billie_due_dates"
    private const val ALERT = "com.appdev.billang.BILLIE_ALERT"
    private const val STORED = "scheduled_reminders"
    private const val OWNER = "owner"

    private fun preferences(context: Context) =
        context.getSharedPreferences("billie_reminders", Context.MODE_PRIVATE)

    fun canNotify(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < 26 ||
            manager.getNotificationChannel(ID)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    fun enabled(context: Context, user: String): Boolean =
        preferences(context).getBoolean("enabled:$user", false) && canNotify(context)

    fun setEnabled(context: Context, user: String, enabled: Boolean): Boolean {
        preferences(context).edit().putBoolean("enabled:$user", enabled).apply()
        if (!enabled) clear(context)
        return enabled(context, user)
    }

    private fun saved(context: Context) =
        JSONObject(preferences(context).getString(STORED, "{}") ?: "{}")

    private fun alarmIntent(context: Context, key: String) =
        PendingIntent.getBroadcast(context, 0, Intent(context, BillieReminderReceiver::class.java).apply {
            action = ALERT
            data = Uri.Builder().scheme("billang-reminder").authority("due").appendPath(key).build()
        }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun schedule(context: Context, key: String, time: Long) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = alarmIntent(context, key)
        if (Build.VERSION.SDK_INT >= 23) {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, intent)
        } else {
            alarms.set(AlarmManager.RTC_WAKEUP, time, intent)
        }
    }

    fun sync(context: Context, user: String, items: List<Map<String, Any>>) {
        val prefs = preferences(context)
        if (prefs.getString(OWNER, null) != user) clear(context)
        val previous = saved(context)
        val next = JSONObject()
        if (enabled(context, user)) {
            for (item in items) {
                val key = item["key"] as? String ?: continue
                val time = (item["time"] as? Number)?.toLong() ?: continue
                if (item["message"] !is String) continue
                // Preserve an existing alarm when Android is delaying it past its target time.
                if (time <= System.currentTimeMillis() &&
                    previous.optJSONObject(key)?.optLong("time") != time
                ) continue
                next.put(key, JSONObject(item))
            }
        }
        prefs.edit().putString(OWNER, user).putString(STORED, next.toString()).apply()
        val alarms = context.getSystemService(AlarmManager::class.java)
        val notifications = context.getSystemService(NotificationManager::class.java)
        for (key in previous.keys()) {
            if (!next.has(key)) {
                alarms.cancel(alarmIntent(context, key))
                notifications.cancel(key, 0)
            }
        }
        for (key in next.keys()) {
            val time = next.getJSONObject(key).getLong("time")
            if (previous.optJSONObject(key)?.optLong("time") != time) schedule(context, key, time)
        }
    }

    fun clear(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        for (key in saved(context).keys()) alarms.cancel(alarmIntent(context, key))
        preferences(context).edit().remove(STORED).remove(OWNER).apply()
        context.getSystemService(NotificationManager::class.java).cancelAll()
    }

    private fun stillDue(key: String, item: JSONObject): Boolean {
        return runCatching {
            val url = java.net.URL(item.getString("url").trimEnd('/') + "/rest/v1/rpc/bill_reminder_due")
            val connection = url.openConnection() as javax.net.ssl.HttpsURLConnection
            try {
                connection.connectTimeout = 2500
                connection.readTimeout = 3000
                connection.requestMethod = "POST"
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.setRequestProperty("apikey", item.getString("apiKey"))
                val body = JSONObject().put("device_token", item.getString("token"))
                    .put("target_bill", key.substringBefore(':')).put("expected_due", item.getString("due"))
                connection.outputStream.use { it.write(body.toString().toByteArray()) }
                connection.responseCode == 200 && connection.inputStream.bufferedReader().use { it.readText().trim() == "true" }
            } finally {
                connection.disconnect()
            }
        }.getOrDefault(false)
    }

    fun receive(context: Context, intent: Intent) {
        val owner = preferences(context).getString(OWNER, null) ?: return
        if (!enabled(context, owner)) return
        val reminders = saved(context)
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            for (key in reminders.keys()) {
                val time = reminders.getJSONObject(key).getLong("time")
                if (time > System.currentTimeMillis()) schedule(context, key, time)
            }
            return
        }
        if (intent.action != ALERT) return
        val key = intent.data?.lastPathSegment ?: return
        val reminder = reminders.optJSONObject(key) ?: return
        if (!stillDue(key, reminder)) return
        if (preferences(context).getString(OWNER, null) != owner || !enabled(context, owner) ||
            !saved(context).has(key)) return
        val message = reminder.getString("message")
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(ID, "Paalala ni Billie", NotificationManager.IMPORTANCE_DEFAULT))
        }
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java).apply {
            action = OPEN
            data = Uri.Builder().scheme("billang-reminder").authority("open").appendPath(key.substringBefore(':')).build()
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, ID)
            else @Suppress("DEPRECATION") Notification.Builder(context)
        manager.notify(key, 0, builder.setSmallIcon(R.drawable.ic_billie_reminder)
            .setContentTitle("Paalala ni Billie").setContentText(message)
            .setStyle(Notification.BigTextStyle().bigText(message))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(open).setAutoCancel(true).build())
    }
}

class BillieReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        Thread {
            try { BillieReminders.receive(context, intent) } finally { pending.finish() }
        }.start()
    }
}
