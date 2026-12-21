package cn.wumin.clock

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Hosts Flutter without FlutterActivity so API 27 class verification
/// does not load predictive-back types missing on Android 8.1.
class MainActivity : FlutterFragmentActivity() {
    private var voice: VoiceBridge? = null
    private var appsChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val alarmChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AlarmBridge.CHANNEL,
        )
        AppForeground.alarmChannel = alarmChannel
        alarmChannel.setMethodCallHandler { call, result -> AlarmBridge.handle(this, call, result) }
        val voiceChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VoiceBridge.CHANNEL,
        )
        val bridge = VoiceBridge(this, voiceChannel)
        voice = bridge
        voiceChannel.setMethodCallHandler { call, result -> bridge.handle(call, result) }
        val calendarChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DeviceCalendar.CHANNEL,
        )
        calendarChannel.setMethodCallHandler { call, result ->
            DeviceCalendar.handle(this, call, result)
        }
        val apps = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AppLauncher.CHANNEL,
        )
        appsChannel = apps
        apps.setMethodCallHandler { call, result ->
            AppLauncher.handle(this, call, result)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        voice?.onRequestPermissionsResult(requestCode, grantResults)
        DeviceCalendar.onRequestPermissionsResult(this, requestCode, grantResults)
    }

    override fun onResume() {
        super.onResume()
        AppForeground.resumed = true
        appsChannel?.let { AppLauncher.onForeground(this, it) }
    }

    override fun onPause() {
        AppForeground.resumed = false
        super.onPause()
    }

    override fun onDestroy() {
        if (AppForeground.alarmChannel != null) {
            AppForeground.alarmChannel = null
        }
        voice?.dispose()
        voice = null
        AppLauncher.onHostDestroyed()
        super.onDestroy()
    }
}
