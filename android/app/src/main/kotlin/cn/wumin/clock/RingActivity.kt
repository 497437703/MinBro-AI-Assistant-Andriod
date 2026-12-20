package cn.wumin.clock

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Same host as [MainActivity]: not FlutterActivity, so Android 8.1 does not
/// load predictive-back types missing on this API.
class RingActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD,
        )
        super.onCreate(savedInstanceState)
        val id = intent.getStringExtra(AlarmReceiver.EXTRA_ID) ?: "unknown"
        val soundId = intent.getStringExtra(AlarmReceiver.EXTRA_SOUND) ?: "radar"
        RingPlayer.start(this, id, soundId)
    }

    override fun getInitialRoute(): String {
        val kind = Uri.encode(intent.getStringExtra(AlarmReceiver.EXTRA_KIND) ?: "alarm")
        val id = Uri.encode(intent.getStringExtra(AlarmReceiver.EXTRA_ID) ?: "")
        val label = Uri.encode(intent.getStringExtra(AlarmReceiver.EXTRA_LABEL) ?: "")
        val sound = Uri.encode(intent.getStringExtra(AlarmReceiver.EXTRA_SOUND) ?: "radar")
        return "/ring?kind=$kind&id=$id&label=$label&sound=$sound"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AlarmBridge.CHANNEL)
            .setMethodCallHandler { call, result -> AlarmBridge.handle(this, call, result) }
    }

    companion object {
        fun intent(context: Context, kind: String, id: String, label: String, soundId: String): Intent {
            return Intent(context, RingActivity::class.java).apply {
                putExtra(AlarmReceiver.EXTRA_KIND, kind)
                putExtra(AlarmReceiver.EXTRA_ID, id)
                putExtra(AlarmReceiver.EXTRA_LABEL, label)
                putExtra(AlarmReceiver.EXTRA_SOUND, soundId)
            }
        }
    }
}
