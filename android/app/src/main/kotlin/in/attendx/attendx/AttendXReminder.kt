package `in`.attendx.attendx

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
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** Native scheduling of an explicit, locally computed queue. No attendance is mutated. */
class AttendXReminder : BroadcastReceiver() {
    companion object {
        private const val CHANNEL = "attendx_attendance_v1"
        private const val ACTION = "in.attendx.attendx.REMIND"
        private fun prefs(c: Context) = c.getSharedPreferences("attendx_reminder", Context.MODE_PRIVATE)
        // Preserve pre-class and warning choices. Daily is a product schedule.
        fun mask(c: Context): Int = prefs(c).getInt("mask", if (prefs(c).getInt("minute", -1) >= 0) 7 else 0) or 2
        fun lead(c: Context): Int = prefs(c).getInt("lead", 10)
        private fun enabled(c: Context, event: JSONObject): Boolean {
            // On upgrade ignore legacy last-class alarms until the first plan sync.
            if (event.optString("kind") == "daily" && event.optInt("minute", -1) != 1320) return false
            val flag = when (event.optString("kind")) { "pre" -> 1; "daily" -> 2; "low" -> 4; else -> 0 }
            return (mask(c) and flag) != 0
        }
        private fun due(c: Context, event: JSONObject): Long = if (event.optString("kind") == "pre")
            event.optLong("expires") - lead(c) * 60_000L else event.optLong("at")
        private fun cancelNotice(c: Context, id: String) {
            val manager = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(id, 8204)
            manager.cancel(id.hashCode()) // remove notices from older builds too
        }
        private fun alarm(c: Context) = PendingIntent.getBroadcast(c, 8201,
            Intent(c, AttendXReminder::class.java).setAction(ACTION), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        private fun rows(c: Context): List<JSONObject> = try {
            val json = JSONArray(prefs(c).getString("plan", "[]") ?: "[]")
            (0 until json.length()).map { json.getJSONObject(it) }
        } catch (_: Exception) { emptyList() }
        fun set(c: Context, mask: Int, lead: Int) {
            require(mask in 0..7 && lead in listOf(5, 10, 15, 30))
            prefs(c).edit().putInt("mask", mask or 2).putInt("lead", lead).apply()
            rows(c).filterNot { enabled(c, it) }.forEach { cancelNotice(c, it.optString("id")) }
            schedule(c)
        }
        fun sync(c: Context, json: String): Boolean {
            require(json.length <= 2_000_000)
            val parsed = JSONArray(json)
            require(parsed.length() <= 5000)
            val nextIds = (0 until parsed.length()).map { parsed.getJSONObject(it).optString("id") }.toSet()
            // Dismiss notices for cancellations, resolved days, recovered subjects and archived semesters.
            rows(c).filter { it.optString("id") !in nextIds }.forEach { cancelNotice(c, it.optString("id")) }
            val delivered = sent(c)
            // An attendance warning may repeat only after recovery or escalation.
            delivered.removeAll { it.contains("/low/") && it !in nextIds }
            prefs(c).edit().putString("plan", json).putStringSet("sent", delivered).apply()
            schedule(c)
            return nextIds.any { it.contains("/daily/") }
        }
        private fun sent(c: Context): MutableSet<String> = prefs(c).getStringSet("sent", emptySet())!!.toMutableSet()
        private fun notificationsAllowed(c: Context): Boolean {
            val manager = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
            if (!manager.areNotificationsEnabled()) return false
            if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE) return false
            return true
        }
        fun test(c: Context): Boolean {
            if (!notificationsAllowed(c)) return false
            val manager = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel(CHANNEL, "Attendance and classes", NotificationManager.IMPORTANCE_DEFAULT))
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL) else Notification.Builder(c)
            builder.setSmallIcon(R.drawable.attendx_notification).setContentTitle("AttendX test")
                .setContentText("Notifications are working on this device.").setAutoCancel(true)
            manager.notify("attendx-test", 8205, builder.build())
            return true
        }
        // Restore wall-clock lecture times after a clock/time-zone change.
        // Do not preserve potentially stale bunk advice across such changes.
        fun rebase(c: Context) {
            val rebuilt = JSONArray()
            for (event in rows(c)) {
                if (event.optString("kind") !in listOf("pre", "daily")) continue
                try {
                    val pieces = event.getString("day").split("-").map { it.toInt() }
                    val minute = event.getInt("minute")
                    val local = java.util.Calendar.getInstance().apply {
                        clear(); set(pieces[0], pieces[1] - 1, pieces[2], minute / 60, minute % 60)
                    }
                    val at = local.timeInMillis
                    if (event.optString("kind") == "pre") {
                        event.put("at", at - lead(c) * 60_000L).put("expires", at)
                        event.put("body", "Upcoming class. Open AttendX for current time and attendance advice.")
                    } else {
                        local.add(java.util.Calendar.DAY_OF_MONTH, 1)
                        local.set(java.util.Calendar.HOUR_OF_DAY, 0); local.set(java.util.Calendar.MINUTE, 0)
                        event.put("at", at).put("expires", local.timeInMillis)
                    }
                    rebuilt.put(event)
                } catch (_: Exception) { /* Legacy queue without wall-clock fields must be refreshed in app. */ }
            }
            prefs(c).edit().putString("plan", rebuilt.toString()).apply()
            schedule(c)
        }
        fun schedule(c: Context) {
            val manager = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pi = alarm(c)
            manager.cancel(pi)
            if (!notificationsAllowed(c)) return
            val now = System.currentTimeMillis()
            val delivered = sent(c)
            val events = rows(c).filter { enabled(c, it) && it.optLong("expires") > now && !delivered.contains(it.optString("id")) &&
                (it.optString("kind") != "daily" || "day/" + it.optString("day") !in delivered) }
            val next = events.minOfOrNull { due(c, it) } ?: return
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, maxOf(next, now + 500), pi)
        }
    }
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_TIME_CHANGED || intent.action == Intent.ACTION_TIMEZONE_CHANGED) {
            (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancelAll()
            rebase(context); return
        }
        if (intent.action != ACTION) { schedule(context); return }
        val now = System.currentTimeMillis()
        val delivered = sent(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val allowed = notificationsAllowed(context)
        if (allowed) {
            if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel(CHANNEL, "Attendance and classes", NotificationManager.IMPORTANCE_DEFAULT))
            val open = PendingIntent.getActivity(context, 8202, Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            for (event in rows(context)) {
                val id = event.optString("id")
                if (!enabled(context, event) || due(context, event) > now || event.optLong("expires") <= now || id in delivered) continue
                val daily = event.optString("kind") == "daily"
                // Do not send twice after a semester switch or a same-day resync.
                val once = if (daily) "day/" + event.optString("day") else id
                if (once in delivered) continue
                val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL) else Notification.Builder(context)
                builder.setSmallIcon(R.drawable.attendx_notification).setContentTitle(event.optString("title"))
                    .setContentText(event.optString("body")).setStyle(Notification.BigTextStyle().bigText(event.optString("body")))
                    .setContentIntent(open).setAutoCancel(true)
                if (Build.VERSION.SDK_INT >= 26) builder.setTimeoutAfter(event.optLong("expires") - now)
                try {
                    manager.notify(id, 8204, builder.build())
                    delivered.add(id)
                    delivered.add(once)
                } catch (_: SecurityException) {
                    // Permission may have changed between the check and delivery.
                    break
                }
            }
        }
        // Blocked notifications are not recorded as delivered. Scheduling pauses until
        // the next sync or settings change, at which point unexpired notices can resume.
        // Retain delivered keys still in the queue; bound storage across semesters.
        if (delivered.size > 10000) delivered.retainAll(rows(context).flatMap {
            listOf(it.optString("id"), "day/" + it.optString("day"))
        }.toSet())
        prefs(context).edit().putStringSet("sent", delivered).apply()
        schedule(context)
    }
}
