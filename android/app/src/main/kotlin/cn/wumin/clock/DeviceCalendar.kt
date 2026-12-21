package cn.wumin.clock

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.provider.CalendarContract
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar
import java.util.TimeZone

/**
 * Reads today's events from the on-device calendar. No account login and
 * no browser. The result is only titles and start times.
 */
object DeviceCalendar {
    const val CHANNEL = "cn.wumin.clock/calendar"
    const val REQ = 72

    private var pending: MethodChannel.Result? = null

    fun handle(activity: Activity, call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "todayEvents") {
            result.notImplemented()
            return
        }
        if (!granted(activity)) {
            pending?.success(denied())
            pending = result
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.READ_CALENDAR),
                REQ,
            )
            return
        }
        result.success(grantedPayload(activity))
    }

    fun onRequestPermissionsResult(
        activity: Activity,
        requestCode: Int,
        grantResults: IntArray,
    ) {
        if (requestCode != REQ) return
        val result = pending
        pending = null
        if (result == null) return
        val ok = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (!ok) {
            result.success(denied())
            return
        }
        result.success(grantedPayload(activity))
    }

    private fun granted(activity: Activity): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.READ_CALENDAR,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun denied(): Map<String, Any> {
        return mapOf("granted" to false, "events" to emptyList<Map<String, Any>>())
    }

    private fun grantedPayload(activity: Activity): Map<String, Any> {
        return queryToday(activity)
    }

    private fun failed(): Map<String, Any> {
        return mapOf(
            "granted" to true,
            "ok" to false,
            "events" to emptyList<Map<String, Any>>(),
        )
    }

    private fun queryToday(activity: Activity): Map<String, Any> {
        val start = Calendar.getInstance()
        start.set(Calendar.HOUR_OF_DAY, 0)
        start.set(Calendar.MINUTE, 0)
        start.set(Calendar.SECOND, 0)
        start.set(Calendar.MILLISECOND, 0)
        val end = start.clone() as Calendar
        end.add(Calendar.DAY_OF_YEAR, 1)
        val builder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        android.content.ContentUris.appendId(builder, start.timeInMillis)
        android.content.ContentUris.appendId(builder, end.timeInMillis)
        val events = mutableListOf<Map<String, Any>>()
        try {
            val cursor = activity.contentResolver.query(
                builder.build(),
                arrayOf(
                    CalendarContract.Instances.TITLE,
                    CalendarContract.Instances.BEGIN,
                    CalendarContract.Instances.END,
                    CalendarContract.Instances.START_DAY,
                    CalendarContract.Instances.END_DAY,
                    CalendarContract.Events.ALL_DAY,
                ),
                null,
                null,
                CalendarContract.Instances.BEGIN,
            ) ?: return failed()
            cursor.use {
                val titleCol = it.getColumnIndex(CalendarContract.Instances.TITLE)
                val beginCol = it.getColumnIndex(CalendarContract.Instances.BEGIN)
                val endCol = it.getColumnIndex(CalendarContract.Instances.END)
                val startDayCol = it.getColumnIndex(CalendarContract.Instances.START_DAY)
                val endDayCol = it.getColumnIndex(CalendarContract.Instances.END_DAY)
                val allDayCol = it.getColumnIndex(CalendarContract.Events.ALL_DAY)
                while (it.moveToNext()) {
                    val title = if (titleCol >= 0) it.getString(titleCol).orEmpty() else ""
                    if (title.isBlank()) continue
                    val allDay = allDayCol >= 0 && it.getInt(allDayCol) == 1
                    if (allDay && startDayCol >= 0) {
                        val startDay = it.getInt(startDayCol)
                        val endDay = if (endDayCol >= 0) it.getInt(endDayCol) else startDay
                        val lastInclusive = if (endDay >= startDay) endDay else startDay
                        val localStart = julianToLocalMidnight(startDay)
                        events.add(
                            mapOf(
                                "title" to title,
                                "start" to localStart,
                                "end" to julianToLocalMidnight(lastInclusive + 1),
                                "allDay" to true,
                            ),
                        )
                        continue
                    }
                    val begin = if (beginCol >= 0) it.getLong(beginCol) else 0L
                    val finish = if (endCol >= 0) it.getLong(endCol) else 0L
                    if (begin <= 0L) continue
                    events.add(
                        mapOf(
                            "title" to title,
                            "start" to begin,
                            "end" to if (finish > begin) finish else begin,
                            "allDay" to false,
                        ),
                    )
                }
            }
        } catch (_: Throwable) {
            return failed()
        }
        return mapOf("granted" to true, "ok" to true, "events" to events)
    }

    /** Calendar all-day days are Julian dates. UTC midnight would shift the local day. */
    private fun julianToLocalMidnight(julian: Int): Long {
        val utcMidnight = (julian - 2440588L) * 86_400_000L
        val utc = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        utc.timeInMillis = utcMidnight
        val local = Calendar.getInstance()
        local.clear()
        local.set(
            utc.get(Calendar.YEAR),
            utc.get(Calendar.MONTH),
            utc.get(Calendar.DAY_OF_MONTH),
            0,
            0,
            0,
        )
        local.set(Calendar.MILLISECOND, 0)
        return local.timeInMillis
    }
}
