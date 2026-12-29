package com.wavedrive.wavedrive

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

object RadioSchedule {
    const val ACTION = "com.wavedrive.WEEKLY"
    private fun prefs(c: Context) = c.getSharedPreferences("radio_schedule", Context.MODE_PRIVATE)
    fun read(c: Context) = prefs(c).getString("rules", "[]") ?: "[]"

    // One alarm for the next event, independent of the wake-up alarm.
    private fun arm(c: Context, raw: String): Boolean {
        val events = JSONArray(raw)
        val now = Calendar.getInstance()
        var next = Long.MAX_VALUE
        var selected = -1
        val used = IntArray(1440)
        for (i in 0 until events.length()) {
            val rule = events.getJSONObject(i)
            val minute = rule.getInt("minute")
            val days = rule.getInt("days")
            require(minute in 0..1439 && days in 1..127)
            if (!rule.getBoolean("enabled")) continue
            require((used[minute] and days) == 0)
            used[minute] = used[minute] or days
            require(rule.isNull("station") || RadioAlarm.validStation(rule.getString("station")))
            val time = WeeklyTime.next(now, minute, days)
            if (time < next) { next = time; selected = i }
        }
        val manager = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        if (selected >= 0 && !RadioAlarm.allowed(c)) return false
        val intent = Intent(c, RadioAlarmReceiver::class.java).setAction(ACTION)
            .putExtra("index", selected).putExtra("due", next)
        val pending = PendingIntent.getBroadcast(c, 72, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if (selected < 0) manager.cancel(pending)
        else if (android.os.Build.VERSION.SDK_INT >= 23)
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pending)
        else manager.setExact(AlarmManager.RTC_WAKEUP, next, pending)
        prefs(c).edit().putLong("due", next).apply()
        return true
    }

    fun restore(c: Context) = runCatching { arm(c, read(c)) }.getOrDefault(false)
    fun save(c: Context, raw: String): Boolean {
        val old = read(c)
        if (runCatching { arm(c, raw) }.getOrDefault(false) &&
            prefs(c).edit().putString("rules", raw).commit()) return true
        prefs(c).edit().putString("rules", old).apply()
        restore(c)
        return false
    }

    fun take(c: Context, intent: Intent): JSONObject? {
        val due = intent.getLongExtra("due", -1)
        if (due < 0 || due != prefs(c).getLong("due", 0)) return null
        val rule = JSONArray(read(c)).optJSONObject(intent.getIntExtra("index", -1))
        prefs(c).edit().remove("due").apply()
        restore(c)
        if (rule == null || !rule.optBoolean("enabled")) return null
        // Never start late music unexpectedly after a long sleep.
        if (!rule.isNull("station") && System.currentTimeMillis() - due > 300000L) return null
        return rule
    }
}
