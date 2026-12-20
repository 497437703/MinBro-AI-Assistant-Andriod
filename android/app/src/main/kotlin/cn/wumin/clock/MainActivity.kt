package cn.wumin.clock

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voice: VoiceBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AlarmBridge.CHANNEL)
            .setMethodCallHandler { call, result -> AlarmBridge.handle(this, call, result) }
        val voiceChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VoiceBridge.CHANNEL,
        )
        val bridge = VoiceBridge(this, voiceChannel)
        voice = bridge
        voiceChannel.setMethodCallHandler { call, result -> bridge.handle(call, result) }
    }

    override fun onDestroy() {
        voice?.dispose()
        voice = null
        super.onDestroy()
    }
}
