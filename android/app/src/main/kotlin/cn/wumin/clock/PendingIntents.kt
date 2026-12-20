package cn.wumin.clock

import android.app.PendingIntent
import android.os.Build

internal fun pendingFlags(): Int {
    var flags = PendingIntent.FLAG_UPDATE_CURRENT
    if (Build.VERSION.SDK_INT >= 31) {
        flags = flags or PendingIntent.FLAG_IMMUTABLE
    }
    return flags
}
