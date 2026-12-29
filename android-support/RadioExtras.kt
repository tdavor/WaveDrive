package com.wavedrive.wavedrive

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.support.v4.media.MediaBrowserCompat
import android.support.v4.media.session.MediaControllerCompat
import android.support.v4.media.session.PlaybackStateCompat
import android.widget.RemoteViews
import org.json.JSONObject
import java.util.Calendar

object RadioCommands {
    fun send(context: Context, command: String, station: String?, done: () -> Unit) {
        val ctx = context.applicationContext
        val handler = Handler(Looper.getMainLooper())
        var browser: MediaBrowserCompat? = null
        var finished = false
        fun finish() {
            if (finished) return
            finished = true
            handler.removeCallbacksAndMessages(null)
            try { browser?.disconnect() } finally { done() }
        }
        browser = MediaBrowserCompat(ctx,
            ComponentName(ctx.packageName, "com.ryanheise.audioservice.AudioService"),
            object : MediaBrowserCompat.ConnectionCallback() {
                override fun onConnected() {
                    try {
                        val controller = MediaControllerCompat(ctx, browser!!.sessionToken)
                        val controls = controller.transportControls
                        when (command) {
                            "car", "detach", "schedule" -> {
                                val payload = station ?: "{}"
                                if (command == "schedule" || WaveBluetooth.current(ctx, payload)) {
                                    controls.playFromMediaId("wave:$command", Bundle().apply {
                                        putString("waveEvent", payload)
                                    })
                                }
                            }
                            "alarm" -> {
                                val json = JSONObject(station ?: "{}")
                                val extras = Bundle().apply { putString("alarmStation", station) }
                                controls.playFromMediaId(json.getString("stationuuid"), extras)
                            }
                            "resume" -> {
                                if (controller.playbackState?.state != PlaybackStateCompat.STATE_PLAYING &&
                                    controller.playbackState?.state != PlaybackStateCompat.STATE_BUFFERING) controls.play()
                            }
                            "next" -> controls.skipToNext()
                            "previous" -> controls.skipToPrevious()
                            "toggle" -> if (controller.playbackState?.state == PlaybackStateCompat.STATE_PLAYING ||
                                controller.playbackState?.state == PlaybackStateCompat.STATE_BUFFERING) controls.pause() else controls.play()
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("WaveDrive", "Media command failed", e)
                    } finally {
                        handler.postDelayed({ finish() }, 1000)
                    }
                }
                override fun onConnectionFailed() = finish()
                override fun onConnectionSuspended() = finish()
            }, null)
        handler.postDelayed({ finish() }, 8000)
        try { browser?.connect() } catch (_: Exception) { finish() }
    }
}

object RadioAlarm {
    private fun prefs(c: Context) = c.getSharedPreferences("wavedrive_alarm", Context.MODE_PRIVATE)
    private fun manager(c: Context) = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    fun allowed(c: Context) = Build.VERSION.SDK_INT < 31 || manager(c).canScheduleExactAlarms()
    private fun pending(c: Context) = PendingIntent.getBroadcast(c, 71,
        Intent(c, RadioAlarmReceiver::class.java).setAction("com.wavedrive.ALARM"),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    fun read(c: Context): Map<String, Any?> = mapOf(
        "enabled" to prefs(c).getBoolean("enabled", false),
        "hour" to prefs(c).getInt("hour", 7), "minute" to prefs(c).getInt("minute", 0),
        "days" to prefs(c).getInt("days", 127), "station" to prefs(c).getString("station", null),
        "allowed" to allowed(c))
    fun save(c: Context, enabled: Boolean, hour: Int, minute: Int, days: Int, station: String?): Boolean {
        require(hour in 0..23 && minute in 0..59 && days in 1..127)
        if (enabled && (!allowed(c) || !validStation(station))) return false
        // Schedule first: a rejected system alarm must not be reported as saved.
        if (!applySchedule(c, enabled, hour, minute, days)) return false
        val saved = prefs(c).edit().putBoolean("enabled", enabled).putInt("hour", hour).putInt("minute", minute)
            .putInt("days", days).putString("station", station).commit()
        if (!saved) schedule(c)
        return saved
    }
    fun validStation(raw: String?): Boolean = runCatching {
        val json = JSONObject(raw ?: "")
        val uri = android.net.Uri.parse(json.getString("url_resolved"))
        json.getString("stationuuid").isNotBlank() && json.getString("name").isNotBlank() &&
            (uri.scheme == "https" || uri.scheme == "http") && !uri.host.isNullOrBlank()
    }.getOrDefault(false)

    fun schedule(c: Context): Boolean {
        val p = prefs(c)
        val enabled = p.getBoolean("enabled", false)
        if (enabled && !validStation(p.getString("station", null))) return false
        return applySchedule(c, enabled, p.getInt("hour", 7), p.getInt("minute", 0), p.getInt("days", 127))
    }

    private fun applySchedule(c: Context, enabled: Boolean, hour: Int, minute: Int, days: Int): Boolean {
        return try {
            if (!enabled) {
                manager(c).cancel(pending(c))
                return true
            }
            if (!allowed(c)) return false
            val now = System.currentTimeMillis()
            for (offset in 0..7) {
                val date = Calendar.getInstance().apply {
                    add(Calendar.DAY_OF_YEAR, offset)
                    set(Calendar.HOUR_OF_DAY, hour)
                    set(Calendar.MINUTE, minute)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                val bit = (date.get(Calendar.DAY_OF_WEEK) + 5) % 7
                if ((days and (1 shl bit)) == 0 || date.timeInMillis <= now) continue
                val show = PendingIntent.getActivity(c, 72, Intent(c, MainActivity::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                // The same pending intent replaces an existing alarm atomically.
                manager(c).setAlarmClock(AlarmManager.AlarmClockInfo(date.timeInMillis, show), pending(c))
                return true
            }
            false
        } catch (e: Exception) {
            android.util.Log.w("WaveDrive", "Could not schedule radio alarm", e)
            false
        }
    }

}

class RadioAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == RadioSchedule.ACTION) {
            val rule = RadioSchedule.take(context, intent) ?: return
            val pending = goAsync()
            try { RadioCommands.send(context, "schedule", rule.toString()) { pending.finish() } }
            catch (_: Exception) { pending.finish() }
            return
        }
        if (intent.action != "com.wavedrive.ALARM") {
            RadioSchedule.restore(context)
            if (intent.action == Intent.ACTION_BOOT_COMPLETED) WaveBluetooth.reset(context)
            RadioAlarm.schedule(context)
            return
        }
        val state = RadioAlarm.read(context)
        RadioAlarm.schedule(context)
        if (state["enabled"] != true) return
        val result = goAsync()
        try { RadioCommands.send(context, "alarm", state["station"] as? String) { result.finish() } }
        catch (e: Exception) { android.util.Log.w("WaveDrive", "Alarm media service unavailable", e); result.finish() }
    }
}

class WaveDriveWidget : AppWidgetProvider() {
    companion object {
        const val STATE = "com.wavedrive.WIDGET_STATE"
        private fun prefs(c: Context) = c.getSharedPreferences("wavedrive_widget", Context.MODE_PRIVATE)
        fun render(c: Context) {
            val manager = AppWidgetManager.getInstance(c)
            val ids = manager.getAppWidgetIds(ComponentName(c, WaveDriveWidget::class.java))
            for (id in ids) {
                val p = prefs(c)
                val view = RemoteViews(c.packageName, R.layout.wavedrive_widget)
                view.setTextViewText(R.id.widget_station, p.getString("station", "WaveDrive"))
                view.setTextViewText(R.id.widget_song, p.getString("song", "Your road. Your radio."))
                view.setTextViewText(R.id.widget_toggle, if (p.getBoolean("playing", false)) "Ⅱ" else "▶")
                val image = p.getString("art", null)
                val bitmap = try { image?.let { c.contentResolver.openInputStream(android.net.Uri.parse(it))?.use { stream -> android.graphics.BitmapFactory.decodeStream(stream) } } } catch (_: Exception) { null }
                if (bitmap != null) view.setImageViewBitmap(R.id.widget_logo, bitmap)
                else view.setImageViewResource(R.id.widget_logo, R.drawable.wavedrive_launch_logo)
                val open = PendingIntent.getActivity(c, 80, Intent(c, MainActivity::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                view.setOnClickPendingIntent(R.id.widget_logo, open)
                for ((index, command) in listOf("previous", "toggle", "next").withIndex()) {
                    val click = PendingIntent.getBroadcast(c, 81 + index,
                        Intent(c, WaveDriveWidget::class.java).setAction("com.wavedrive.WIDGET_" + command),
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                    view.setOnClickPendingIntent(listOf(R.id.widget_previous, R.id.widget_toggle, R.id.widget_next)[index], click)
                }
                manager.updateAppWidget(id, view)
            }
        }
    }
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = render(context)
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action ?: return
        if (action == STATE) {
            val edit = prefs(context).edit()
            if (intent.hasExtra("station")) edit.putString("station", intent.getStringExtra("station"))
            if (intent.hasExtra("song")) edit.putString("song", intent.getStringExtra("song"))
            if (intent.hasExtra("art")) edit.putString("art", intent.getStringExtra("art"))
            if (intent.hasExtra("playing")) edit.putBoolean("playing", intent.getBooleanExtra("playing", false))
            edit.apply()
            render(context)
        } else if (action.startsWith("com.wavedrive.WIDGET_")) {
            val command = action.substringAfter("com.wavedrive.WIDGET_")
            if (command !in listOf("previous", "toggle", "next")) return
            val result = goAsync()
            try { RadioCommands.send(context, command, null) { result.finish() } }
            catch (e: Exception) { android.util.Log.w("WaveDrive", "Widget media service unavailable", e); result.finish() }
        }
    }
}
