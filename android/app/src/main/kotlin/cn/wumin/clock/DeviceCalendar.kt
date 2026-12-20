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
        return mapOf("granted" to true, "events" to queryToday(activity))
    }

    private fun queryToday(activity: Activity): List<Map<String, Any>> {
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
            activity.contentResolver.query(
                builder.build(),
                arrayOf(CalendarContract.Instances.TITLE, CalendarContract.Instances.BEGIN),
                null,
                null,
                CalendarContract.Instances.BEGIN,
            )?.use { cursor ->
                val titleCol = cursor.getColumnIndex(CalendarContract.Instances.TITLE)
                val beginCol = cursor.getColumnIndex(CalendarContract.Instances.BEGIN)
                while (cursor.moveToNext()) {
                    val title = if (titleCol >= 0) cursor.getString(titleCol).orEmpty() else ""
                    val begin = if (beginCol >= 0) cursor.getLong(beginCol) else 0L
                    if (title.isBlank() || begin <= 0L) continue
                    events.add(mapOf("title" to title, "start" to begin))
                }
            }
        } catch (_: Throwable) {
        }
        return events
    }
}
