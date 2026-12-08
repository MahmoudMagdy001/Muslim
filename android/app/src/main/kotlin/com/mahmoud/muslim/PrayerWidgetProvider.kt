package com.mahmoud.muslim

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

class PrayerWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH_WIDGET ||
            intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_TIMEZONE_CHANGED ||
            intent.action == Intent.ACTION_TIME_CHANGED
        ) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, PrayerWidgetProvider::class.java),
            )
            if (ids.isNotEmpty()) {
                onUpdate(context, manager, ids)
            }
        }
    }

    private fun updateWidget(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
    ) {
        val views = RemoteViews(context.packageName, R.layout.prayer_widget)
        val prefs = HomeWidgetPlugin.getData(context)
        val json = prefs.getString("prayer_schedule_json", null)

        // Tap widget -> open MainActivity
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val tapPending = PendingIntent.getActivity(
            context,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        views.setOnClickPendingIntent(R.id.widget_root, tapPending)

        if (json.isNullOrEmpty()) {
            applyEmptyState(views)
            appWidgetManager.updateAppWidget(appWidgetId, views)
            return
        }

        try {
            val arr = JSONArray(json)
            val nowMs = System.currentTimeMillis()

            var nextId: String? = null
            var nextName: String? = null
            var nextMs = -1L

            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                val id = obj.optString("id", "")
                val ms = obj.optLong("ms", 0L)
                if (ms <= nowMs) continue

                // Compact widget shows the 5 daily prayers only (skip Sunrise)
                val hasAzan = if (obj.has("azan")) obj.optBoolean("azan", true) else id != "Sunrise"
                if (!hasAzan) continue

                nextId = id
                nextName = obj.optString("name", "")
                nextMs = ms
                break
            }

            if (nextName.isNullOrEmpty() || nextMs <= nowMs) {
                applyEmptyState(views)
                appWidgetManager.updateAppWidget(appWidgetId, views)
                return
            }

            views.setImageViewResource(R.id.widget_prayer_icon, iconForPrayer(nextId))
            views.setInt(R.id.widget_prayer_icon, "setColorFilter", COLOR_GOLD)
            views.setTextViewText(R.id.widget_next_label, "الصلاة القادمة")
            views.setTextViewText(R.id.widget_next_prayer, nextName)
            views.setTextViewText(R.id.widget_next_time, formatArabic12Hour(nextMs))
            views.setViewVisibility(R.id.widget_countdown_row, View.VISIBLE)

            val remainingMs = nextMs - nowMs
            val base = SystemClock.elapsedRealtime() + remainingMs
            views.setChronometer(R.id.widget_countdown, base, null, true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                views.setChronometerCountDown(R.id.widget_countdown, true)
            }

            scheduleNextWidgetRefresh(context, nextMs + 1500L)
        } catch (_: Exception) {
            applyEmptyState(views)
        }

        appWidgetManager.updateAppWidget(appWidgetId, views)
    }

    private fun applyEmptyState(views: RemoteViews) {
        views.setImageViewResource(R.id.widget_prayer_icon, R.drawable.widget_ic_dhuhr)
        views.setInt(R.id.widget_prayer_icon, "setColorFilter", COLOR_GOLD)
        views.setTextViewText(R.id.widget_next_label, "افتح التطبيق للتحديث")
        views.setTextViewText(R.id.widget_next_prayer, "مواقيت الصلاة")
        views.setTextViewText(R.id.widget_next_time, "--:--")
        views.setViewVisibility(R.id.widget_countdown_row, View.GONE)
    }

    private fun iconForPrayer(id: String?): Int = when (id) {
        "Fajr" -> R.drawable.widget_ic_fajr
        "Dhuhr" -> R.drawable.widget_ic_dhuhr
        "Asr" -> R.drawable.widget_ic_asr
        "Maghrib" -> R.drawable.widget_ic_maghrib
        "Isha" -> R.drawable.widget_ic_isha
        else -> R.drawable.widget_ic_dhuhr
    }

    private fun formatArabic12Hour(ms: Long): String {
        val date = Date(ms)
        val cal = Calendar.getInstance().apply { timeInMillis = ms }
        val digits = SimpleDateFormat("hh:mm", Locale.US).format(date)
        val period = if (cal.get(Calendar.HOUR_OF_DAY) >= 12) "م" else "ص"
        return "${toArabicDigits(digits)} $period"
    }

    private fun toArabicDigits(input: String): String {
        val sb = StringBuilder(input.length)
        for (ch in input) {
            sb.append(
                when (ch) {
                    in '0'..'9' -> ('٠'.code + (ch - '0')).toChar()
                    else -> ch
                },
            )
        }
        return sb.toString()
    }

    private fun scheduleNextWidgetRefresh(context: Context, triggerAtMs: Long) {
        try {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, PrayerWidgetProvider::class.java).apply {
                action = ACTION_REFRESH_WIDGET
            }
            val pending = PendingIntent.getBroadcast(
                context,
                WIDGET_ALARM_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC, triggerAtMs, pending)
        } catch (_: Exception) {}
    }

    companion object {
        private const val ACTION_REFRESH_WIDGET = "com.mahmoud.muslim.REFRESH_PRAYER_WIDGET"
        private const val WIDGET_ALARM_REQUEST_CODE = 88001

        private val COLOR_GOLD = Color.parseColor("#C59F48")
    }
}
