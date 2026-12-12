package `in`.attendx.attendx

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class AttendXWidget : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == "in.attendx.attendx.WIDGET_EXPIRE") {
            val manager = AppWidgetManager.getInstance(context)
            onUpdate(context, manager, manager.getAppWidgetIds(ComponentName(context, AttendXWidget::class.java)))
        }
    }
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val data = context.getSharedPreferences("attendx_widget", Context.MODE_PRIVATE)
        val expiry = data.getLong("expires", 0L)
        val expired = expiry > 0 && System.currentTimeMillis() >= expiry
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.attendx_widget)
            views.setTextViewText(R.id.widget_title, if (expired) "Open AttendX to refresh" else data.getString("title", "Open AttendX to sync"))
            views.setTextViewText(R.id.widget_detail, if (expired) "Previous class summary expired." else data.getString("detail", "Attendance stays on your device."))
            views.setTextViewText(R.id.widget_valid, if (expired) "Tap to refresh" else data.getString("validUntil", "Tap to refresh"))
            val open = PendingIntent.getActivity(context, 8301, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            views.setOnClickPendingIntent(R.id.widget_root, open)
            manager.updateAppWidget(id, views)
        }
        val alarm = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val expire = PendingIntent.getBroadcast(context, 8302, Intent(context, AttendXWidget::class.java).setAction("in.attendx.attendx.WIDGET_EXPIRE"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        alarm.cancel(expire)
        if (ids.isNotEmpty() && expiry > System.currentTimeMillis()) alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, expiry, expire)
    }
}
