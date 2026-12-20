package cn.wumin.clock

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Calendar

object AlarmScheduler {
    const val CHANNEL_ID = "clock_ring"
    private const val FILE_NAME = "clock_native.json"
    private const val PREFS = "clock_native"
    private const val KEY_CODES = "request_codes"

    fun elapsedRealtime(): Long = SystemClock.elapsedRealtime()

    fun localTimezoneId(): String = java.util.TimeZone.getDefault().id

    fun localTimezoneDisplayName(): String =
        java.util.TimeZone.getDefault().getDisplayName(false, java.util.TimeZone.LONG)

    /** Civil wall clock from [java.util.TimeZone.getDefault], same source as alarms. */
    fun wallClock(): Map<String, Int> {
        val cal = Calendar.getInstance()
        val javaDow = cal.get(Calendar.DAY_OF_WEEK)
        val dartWeekday = if (javaDow == Calendar.SUNDAY) 7 else javaDow - 1
        return mapOf(
            "year" to cal.get(Calendar.YEAR),
            "month" to cal.get(Calendar.MONTH) + 1,
            "day" to cal.get(Calendar.DAY_OF_MONTH),
            "hour" to cal.get(Calendar.HOUR_OF_DAY),
            "minute" to cal.get(Calendar.MINUTE),
            "second" to cal.get(Calendar.SECOND),
            "weekday" to dartWeekday,
        )
    }

    fun saveAndSchedule(context: Context, alarmsJson: String, timerJson: String?) {
        val root = JSONObject()
        root.put("v", 1)
        root.put("alarmsJson", alarmsJson)
        root.put("timerJson", timerJson ?: JSONObject.NULL)
        File(context.filesDir, FILE_NAME).writeText(root.toString())
        scheduleFromPayload(context, alarmsJson, timerJson)
    }

    fun rescheduleFromDisk(context: Context) {
        val file = File(context.filesDir, FILE_NAME)
        if (!file.exists()) return
        val root = JSONObject(file.readText())
        val alarmsJson = root.optString("alarmsJson", "[]")
        val timerRaw = root.opt("timerJson")
        val timerJson = if (timerRaw == null || timerRaw == JSONObject.NULL) null else timerRaw.toString()
        scheduleFromPayload(context, alarmsJson, timerJson)
    }

    fun snooze(context: Context, id: String, label: String, soundId: String, minutes: Int) {
        val triggerAt = System.currentTimeMillis() + minutes * 60_000L
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val code = requestCode("snooze", id)
        am.setAlarmClock(
            AlarmManager.AlarmClockInfo(triggerAt, showIntent(context)),
            operationIntent(context, "alarm", id, label, soundId, code),
        )
        rememberCode(context, code)
    }

    fun dismissRing(context: Context) {
        RingPlayer.stop()
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        nm.cancelAll()
    }

    fun ringNow(context: Context, kind: String, id: String, label: String, soundId: String) {
        AlarmReceiver.fire(context, kind, id, label, soundId)
    }

    private fun scheduleFromPayload(context: Context, alarmsJson: String, timerJson: String?) {
        cancelRemembered(context)
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val now = System.currentTimeMillis()
        val alarms = JSONArray(if (alarmsJson.isBlank()) "[]" else alarmsJson)
        for (i in 0 until alarms.length()) {
            val alarm = alarms.getJSONObject(i)
            if (!alarm.optBoolean("enabled", false)) continue
            val id = alarm.getString("id")
            val hour = alarm.getInt("hour")
            val minute = alarm.getInt("minute")
            val repeatDays = alarm.optInt("repeatDays", 0)
            val label = alarm.optString("label", "")
            val soundId = alarm.optString("soundId", "radar")
            val triggerAt = nextAlarmMillis(hour, minute, repeatDays, now)
            val code = requestCode("alarm", id)
            am.setAlarmClock(
                AlarmManager.AlarmClockInfo(triggerAt, showIntent(context)),
                operationIntent(context, "alarm", id, label, soundId, code),
            )
            rememberCode(context, code)
        }
        if (timerJson.isNullOrBlank() || timerJson == "null") return
        val timer = JSONObject(timerJson)
        if (!timer.optBoolean("running", false)) return
        val endsAt = timer.optLong("endsAtEpochMillis", 0L)
        if (endsAt <= now) return
        val id = timer.optString("id", "timer")
        val label = timer.optString("label", "计时器")
        val soundId = timer.optString("soundId", "radar")
        val code = requestCode("timer", id)
        am.setAlarmClock(
            AlarmManager.AlarmClockInfo(endsAt, showIntent(context)),
            operationIntent(context, "timer", id, label, soundId, code),
        )
        rememberCode(context, code)
    }

    fun nextAlarmMillis(hour: Int, minute: Int, repeatDays: Int, nowMillis: Long): Long {
        val now = Calendar.getInstance()
        now.timeInMillis = nowMillis
        if (repeatDays == 0) {
            val cal = Calendar.getInstance()
            cal.timeInMillis = nowMillis
            cal.set(Calendar.HOUR_OF_DAY, hour)
            cal.set(Calendar.MINUTE, minute)
            cal.set(Calendar.SECOND, 0)
            cal.set(Calendar.MILLISECOND, 0)
            if (cal.timeInMillis <= nowMillis) {
                cal.add(Calendar.DAY_OF_MONTH, 1)
            }
            return cal.timeInMillis
        }
        for (offset in 0..7) {
            val cal = Calendar.getInstance()
            cal.timeInMillis = nowMillis
            cal.set(Calendar.HOUR_OF_DAY, hour)
            cal.set(Calendar.MINUTE, minute)
            cal.set(Calendar.SECOND, 0)
            cal.set(Calendar.MILLISECOND, 0)
            cal.add(Calendar.DAY_OF_MONTH, offset)
            val bit = cal.get(Calendar.DAY_OF_WEEK) - 1
            if (repeatDays and (1 shl bit) != 0 && cal.timeInMillis > nowMillis) {
                return cal.timeInMillis
            }
        }
        val fallback = Calendar.getInstance()
        fallback.timeInMillis = nowMillis
        fallback.add(Calendar.DAY_OF_MONTH, 1)
        fallback.set(Calendar.HOUR_OF_DAY, hour)
        fallback.set(Calendar.MINUTE, minute)
        fallback.set(Calendar.SECOND, 0)
        fallback.set(Calendar.MILLISECOND, 0)
        return fallback.timeInMillis
    }

    private fun showIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("tab", "alarm")
        }
        return PendingIntent.getActivity(context, 1, intent, pendingFlags())
    }

    private fun operationIntent(
        context: Context,
        kind: String,
        id: String,
        label: String,
        soundId: String,
        code: Int,
    ): PendingIntent {
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            putExtra(AlarmReceiver.EXTRA_KIND, kind)
            putExtra(AlarmReceiver.EXTRA_ID, id)
            putExtra(AlarmReceiver.EXTRA_LABEL, label)
            putExtra(AlarmReceiver.EXTRA_SOUND, soundId)
        }
        return PendingIntent.getBroadcast(context, code, intent, pendingFlags())
    }

    private fun requestCode(kind: String, id: String): Int {
        val hashed = (kind + ":" + id).hashCode() and 0x7fffffff
        return (hashed % 50000) + 10
    }

    private fun rememberCode(context: Context, code: Int) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val existing = prefs.getString(KEY_CODES, "") ?: ""
        val next = (existing.split(',').filter { it.isNotBlank() } + code.toString()).distinct().joinToString(",")
        prefs.edit().putString(KEY_CODES, next).apply()
    }

    private fun cancelRemembered(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val existing = prefs.getString(KEY_CODES, "") ?: ""
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (token in existing.split(',')) {
            val code = token.toIntOrNull() ?: continue
            val dummy = Intent(context, AlarmReceiver::class.java)
            val pi = PendingIntent.getBroadcast(context, code, dummy, pendingFlags())
            am.cancel(pi)
            pi.cancel()
        }
        prefs.edit().putString(KEY_CODES, "").apply()
    }
}
