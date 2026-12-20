package cn.wumin.clock

import io.flutter.plugin.common.MethodChannel

/** Tracks the live Flutter activity so rings can play in-process. */
object AppForeground {
    @Volatile
    var resumed: Boolean = false

    @Volatile
    var alarmChannel: MethodChannel? = null
}
