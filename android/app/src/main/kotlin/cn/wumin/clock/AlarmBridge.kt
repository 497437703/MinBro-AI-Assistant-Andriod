package cn.wumin.clock

import android.app.Activity
import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

object AlarmBridge {
    const val CHANNEL = "cn.wumin.clock/alarm"

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scheduleAll" -> {
                val alarmsJson = call.argument<String>("alarmsJson") ?: "[]"
                val timerJson = call.argument<String>("timerJson")
                AlarmScheduler.saveAndSchedule(context, alarmsJson, timerJson)
                result.success(null)
            }
            "dismissRing" -> {
                AlarmScheduler.dismissRing(context)
                if (context is RingActivity) {
                    context.finish()
                }
                result.success(null)
            }
            "snooze" -> {
                val id = call.argument<String>("id") ?: return result.error("bad_args", "id", null)
                val label = call.argument<String>("label") ?: ""
                val soundId = call.argument<String>("soundId") ?: "radar"
                val minutes = call.argument<Int>("minutes") ?: 9
                AlarmScheduler.dismissRing(context)
                AlarmScheduler.snooze(context, id, label, soundId, minutes)
                if (context is Activity) {
                    context.finish()
                }
                result.success(null)
            }
            "ringNow" -> {
                val kind = call.argument<String>("kind") ?: "alarm"
                val id = call.argument<String>("id") ?: "unknown"
                val label = call.argument<String>("label") ?: ""
                val soundId = call.argument<String>("soundId") ?: "radar"
                AlarmScheduler.ringNow(context, kind, id, label, soundId)
                result.success(null)
            }
            "elapsedRealtime" -> result.success(AlarmScheduler.elapsedRealtime())
            "currentTimeMillis" -> result.success(System.currentTimeMillis())
            "localTimezoneId" -> result.success(AlarmScheduler.localTimezoneId())
            "localTimezoneDisplayName" -> result.success(AlarmScheduler.localTimezoneDisplayName())
            "wallClock" -> result.success(AlarmScheduler.wallClock())
            else -> result.notImplemented()
        }
    }
}
