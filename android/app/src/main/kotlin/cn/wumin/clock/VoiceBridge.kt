package cn.wumin.clock

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * UI-process voice bridge. Never loads sherpa JNI (that lives in `:wake`).
 * Wake/listen go to [WakeIpc]; replies use system TTS.
 */
class VoiceBridge(
    private val activity: Activity,
    private val channel: MethodChannel,
) : RecognitionListener {
    companion object {
        const val CHANNEL = "cn.wumin.clock/voice"
        private const val MIC_REQ = 71
    }

    private val main = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var mode = Mode.IDLE
    private var phrase = "小智"
    private var encoded = "x iǎo zh ì @小智"
    private var restart = false
    private var engine = Engine.NONE
    private var wakeMessenger: Messenger? = null
    private var bound = false
    private var wakeDied = false
    private var pending: Mode? = null

    private enum class Mode { IDLE, WAKE, CONVERSE }
    private enum class Engine { NONE, SPEECH, SHERPA }

    private val fromWake = Messenger(object : Handler(Looper.getMainLooper()) {
        override fun handleMessage(msg: Message) {
            when (msg.what) {
                WakeIpc.MSG_ON_WAKE -> channel.invokeMethod("onWake", null)
                WakeIpc.MSG_ON_SPEECH -> {
                    val text = msg.data.getString(WakeIpc.KEY_TEXT).orEmpty()
                    val isFinal = msg.data.getBoolean(WakeIpc.KEY_FINAL)
                    if (text.isNotBlank()) {
                        channel.invokeMethod(
                            "onSpeech",
                            mapOf("text" to text, "final" to isFinal),
                        )
                    }
                }
                WakeIpc.MSG_ON_STATUS -> {
                    val status = msg.data.getString(WakeIpc.KEY_STATUS).orEmpty()
                    if (status.isNotBlank()) channel.invokeMethod("onStatus", status)
                }
            }
        }
    })

    private val conn = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
            bound = true
            wakeMessenger = Messenger(binder)
            val next = pending
            pending = null
            if (next != null && next != Mode.IDLE) {
                sendToWake(next)
            }
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            bound = false
            wakeMessenger = null
            if (engine == Engine.SHERPA && mode != Mode.IDLE) {
                wakeDied = true
                engine = Engine.NONE
                channel.invokeMethod("onStatus", "本机唤醒进程已退出，时钟仍可用")
                trySpeechFallback()
            }
        }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(modelsPresent() || speechAvailable())
            "startWake" -> {
                phrase = call.argument<String>("phrase") ?: "小智"
                encoded = call.argument<String>("encoded") ?: encoded
                ensureMicThen { start(Mode.WAKE) }
                result.success(null)
            }
            "startConversation" -> {
                ensureMicThen { start(Mode.CONVERSE) }
                result.success(null)
            }
            "startDictation" -> {
                ensureMicThen { start(Mode.CONVERSE) }
                result.success(null)
            }
            "speak" -> {
                val text = call.argument<String>("text").orEmpty()
                ClockTts.speak(activity, text) { result.success(null) }
            }
            "stopSpeak" -> {
                ClockTts.stop()
                result.success(null)
            }
            "stop" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun modelsPresent(): Boolean {
        return try {
            activity.assets.open("sherpa/kws/encoder.onnx").close()
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun speechAvailable(): Boolean {
        return try {
            SpeechRecognizer.isRecognitionAvailable(activity)
        } catch (_: Throwable) {
            false
        }
    }

    private fun ensureMicThen(block: () -> Unit) {
        val granted = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.RECORD_AUDIO),
                MIC_REQ,
            )
            channel.invokeMethod("onStatus", "需要麦克风权限才能唤醒或说话")
            return
        }
        block()
    }

    private fun start(next: Mode) {
        main.post {
            ClockTts.stop()
            stopRecognizer()
            tellWake(WakeIpc.MSG_STOP)
            mode = next
            restart = next != Mode.IDLE
            pending = next
            if (modelsPresent() && !wakeDied) {
                engine = Engine.SHERPA
                bindWake()
                if (bound) sendToWake(next)
                return@post
            }
            trySpeechFallback()
        }
    }

    private fun bindWake() {
        if (bound || wakeDied) return
        try {
            val intent = Intent().setClassName(activity.packageName, WakeIpc.SERVICE)
            val ok = activity.bindService(intent, conn, Context.BIND_AUTO_CREATE)
            if (!ok) {
                wakeDied = true
                trySpeechFallback()
            }
        } catch (_: Throwable) {
            wakeDied = true
            trySpeechFallback()
        }
    }

    private fun sendToWake(next: Mode) {
        val what = if (next == Mode.WAKE) {
            WakeIpc.MSG_START_WAKE
        } else {
            WakeIpc.MSG_START_CONVERSE
        }
        tellWake(
            what,
            Bundle().apply { putString(WakeIpc.KEY_ENCODED, encoded) },
        )
    }

    private fun tellWake(what: Int, data: Bundle = Bundle()) {
        val remote = wakeMessenger ?: return
        try {
            val msg = Message.obtain(null, what)
            msg.data = data
            msg.replyTo = fromWake
            remote.send(msg)
        } catch (_: Exception) {
        }
    }

    private fun trySpeechFallback() {
        if (!restart || mode == Mode.IDLE) return
        if (!speechAvailable()) {
            engine = Engine.NONE
            channel.invokeMethod("onStatus", "本机没有语音识别，时钟仍可用")
            return
        }
        engine = Engine.SPEECH
        try {
            if (recognizer == null) {
                recognizer = SpeechRecognizer.createSpeechRecognizer(activity)
                recognizer?.setRecognitionListener(this)
            }
            listen()
        } catch (_: Throwable) {
            engine = Engine.NONE
            channel.invokeMethod("onStatus", "语音未能启动，时钟仍可用")
        }
    }

    private fun listen() {
        val rec = recognizer ?: return
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
        }
        try {
            rec.startListening(intent)
        } catch (_: Exception) {
            channel.invokeMethod("onStatus", "无法开始听写，时钟仍可用")
        }
    }

    fun stop() {
        restart = false
        mode = Mode.IDLE
        pending = null
        engine = Engine.NONE
        ClockTts.stop()
        tellWake(WakeIpc.MSG_STOP)
        stopRecognizer()
    }

    private fun stopRecognizer() {
        main.post {
            try {
                recognizer?.stopListening()
                recognizer?.cancel()
            } catch (_: Exception) {
            }
        }
    }

    fun dispose() {
        stop()
        ClockTts.release()
        if (bound) {
            try {
                activity.unbindService(conn)
            } catch (_: Exception) {
            }
            bound = false
            wakeMessenger = null
        }
        main.post {
            try {
                recognizer?.destroy()
            } catch (_: Exception) {
            }
            recognizer = null
        }
    }

    override fun onReadyForSpeech(params: Bundle?) {}
    override fun onBeginningOfSpeech() {}
    override fun onRmsChanged(rmsdB: Float) {}
    override fun onBufferReceived(buffer: ByteArray?) {}
    override fun onEndOfSpeech() {}
    override fun onEvent(eventType: Int, params: Bundle?) {}

    override fun onError(error: Int) {
        if (restart && mode != Mode.IDLE && engine == Engine.SPEECH) {
            main.postDelayed({ if (mode != Mode.IDLE) listen() }, 600)
        }
    }

    override fun onResults(results: Bundle?) {
        handleResults(results, isFinal = true)
        if (restart && mode != Mode.IDLE && engine == Engine.SPEECH) {
            main.postDelayed({ if (mode != Mode.IDLE) listen() }, 250)
        }
    }

    override fun onPartialResults(partialResults: Bundle?) {
        handleResults(partialResults, isFinal = false)
    }

    private fun handleResults(bundle: Bundle?, isFinal: Boolean) {
        val heard = bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
            ?: return
        val text = heard.joinToString(" ")
        if (text.isBlank()) return
        when (mode) {
            Mode.WAKE -> {
                val compact = text.replace("\\s+".toRegex(), "")
                val needle = phrase.replace("\\s+".toRegex(), "")
                if (needle.isNotEmpty() && compact.contains(needle)) {
                    channel.invokeMethod("onWake", null)
                }
            }
            Mode.CONVERSE -> {
                channel.invokeMethod(
                    "onSpeech",
                    mapOf("text" to text, "final" to isFinal),
                )
            }
            Mode.IDLE -> {}
        }
    }
}
