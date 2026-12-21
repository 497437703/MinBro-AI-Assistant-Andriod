package cn.wumin.clock

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * UI-process voice bridge. Never loads sherpa JNI (that lives in `:wake`).
 * Wake and dictation go to [WakeIpc]. This panel often has no system
 * recognizer, so a dead `:wake` process is restarted. There is no system
 * recognizer fallback.
 */
class VoiceBridge(
    private val activity: Activity,
    private val channel: MethodChannel,
) {
    companion object {
        const val CHANNEL = "cn.wumin.clock/voice"
        const val MIC_REQ = 71
        private const val MAX_RESTARTS = 5
    }

    private val main = Handler(Looper.getMainLooper())
    private var mode = Mode.IDLE
    private var phrase = "小智"
    private var encoded = "x iǎo zh ì @小智"
    @Volatile
    private var wakeMessenger: Messenger? = null
    private var bound = false
    private var pending: Mode? = null
    private var awaitingPermission = false
    private var restarts = 0
    private var sessionGen = 0
    private var recorder: AudioRecord? = null
    private var micGen = 0
    private var micThread: Thread? = null
    private var micRetries = 0

    private enum class Mode { IDLE, WAKE, CONVERSE }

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
                WakeIpc.MSG_ON_RECORDING -> {
                    restarts = 0
                    channel.invokeMethod("onRecordingStarted", null)
                }
            }
        }
    })

    private val conn = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
            bound = true
            wakeMessenger = Messenger(binder)
            val next = pending
            if (next != null && next != Mode.IDLE) {
                sendToWake(next)
            }
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            bound = false
            wakeMessenger = null
            if (mode == Mode.IDLE) return
            scheduleRestart()
        }
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != MIC_REQ) return
        awaitingPermission = false
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        awaitingPermission = false
        if (!granted) {
            pending = null
            channel.invokeMethod("onStatus", "需要麦克风权限才能唤醒或说话")
            return
        }
        val next = pending
        pending = null
        // stop() clears pending. A grant that arrives after that must not listen.
        if (next == null) return
        start(next)
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(modelsPresent())
            "startWake" -> {
                phrase = call.argument<String>("phrase") ?: "小智"
                encoded = call.argument<String>("encoded") ?: encoded
                result.success(ensureMicThen(Mode.WAKE))
            }
            "startConversation" -> result.success(ensureMicThen(Mode.CONVERSE))
            "speak" -> {
                val text = call.argument<String>("text").orEmpty()
                val timeout = call.argument<Int>("timeoutMs") ?: 4000
                ClockTts.speak(activity, text, timeout) { result.success(null) }
            }
            "playAudio" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null || bytes.isEmpty()) {
                    result.success(0)
                } else {
                    ClockTts.playMp3(activity, bytes) { code -> result.success(code) }
                }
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

    private fun micGranted(): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    /** @return true when listening was started now, false when waiting for permission. */
    private fun ensureMicThen(next: Mode): Boolean {
        if (!micGranted()) {
            pending = next
            if (!awaitingPermission) {
                awaitingPermission = true
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(Manifest.permission.RECORD_AUDIO),
                    MIC_REQ,
                )
                channel.invokeMethod("onStatus", "需要麦克风权限才能唤醒或说话")
            }
            return false
        }
        start(next)
        return true
    }

    private fun start(next: Mode) {
        sessionGen += 1
        val gen = sessionGen
        main.post {
            if (gen != sessionGen) return@post
            ClockTts.stop()
            tellWake(WakeIpc.MSG_STOP)
            mode = next
            pending = next
            restarts = 0
            micRetries = 0
            channel.invokeMethod("onStatus", "正在打开麦克风")
            bindWake()
            if (bound) sendToWake(next)
            startLocalMic()
        }
    }

    /**
     * The foreground activity owns the microphone. `:wake` only runs sherpa.
     * On this panel a recorder opened in the background process stays silent.
     */
    private fun startLocalMic() {
        val existing = recorder
        if (micThread?.isAlive == true &&
            existing != null &&
            existing.recordingState == AudioRecord.RECORDSTATE_RECORDING
        ) {
            channel.invokeMethod("onRecordingStarted", null)
            return
        }
        releaseMic()
        val opened = openRecorder()
        if (opened == null) {
            scheduleMicRetry()
            return
        }
        recorder = opened.first
        micGen += 1
        val gen = micGen
        val rec = opened.first
        val rate = opened.second
        channel.invokeMethod("onRecordingStarted", null)
        val thread = Thread({
            val buf = ShortArray(rate / 10)
            var heard = false
            while (gen == micGen) {
                val n = try {
                    rec.read(buf, 0, buf.size)
                } catch (_: Throwable) {
                    failMic(gen)
                    return@Thread
                }
                if (n < 0) {
                    failMic(gen)
                    return@Thread
                }
                if (n == 0) continue
                if (!heard) {
                    heard = true
                    main.post {
                        if (gen == micGen) micRetries = 0
                    }
                }
                sendPcm(downsample(buf, n, rate))
            }
        }, "clock-mic")
        thread.isDaemon = true
        micThread = thread
        thread.start()
    }

    private fun openRecorder(): Pair<AudioRecord, Int>? {
        val sources = intArrayOf(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            MediaRecorder.AudioSource.MIC,
        )
        val rates = intArrayOf(16000, 48000)
        for (rate in rates) {
            val minBuf = AudioRecord.getMinBufferSize(
                rate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            if (minBuf <= 0) continue
            val buf = (minBuf * 2).coerceAtLeast(rate / 5 * 2)
            for (source in sources) {
                val rec = try {
                    AudioRecord(
                        source,
                        rate,
                        AudioFormat.CHANNEL_IN_MONO,
                        AudioFormat.ENCODING_PCM_16BIT,
                        buf,
                    )
                } catch (_: Throwable) {
                    continue
                }
                if (rec.state != AudioRecord.STATE_INITIALIZED) {
                    rec.release()
                    continue
                }
                try {
                    rec.startRecording()
                } catch (_: Throwable) {
                    rec.release()
                    continue
                }
                if (rec.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                    try {
                        rec.stop()
                    } catch (_: Exception) {
                    }
                    rec.release()
                    continue
                }
                return rec to rate
            }
        }
        return null
    }

    private fun downsample(buf: ShortArray, n: Int, rate: Int): ShortArray {
        if (rate == 16000) return buf.copyOf(n)
        val step = (rate / 16000).coerceAtLeast(1)
        val outLen = n / step
        if (outLen <= 0) return ShortArray(0)
        val out = ShortArray(outLen)
        var i = 0
        while (i < outLen) {
            var sum = 0
            val base = i * step
            var k = 0
            while (k < step && base + k < n) {
                sum += buf[base + k]
                k += 1
            }
            out[i] = (sum / k.coerceAtLeast(1)).toShort()
            i += 1
        }
        return out
    }

    private fun sendPcm(frame: ShortArray) {
        if (frame.isEmpty()) return
        val remote = wakeMessenger ?: return
        try {
            val msg = Message.obtain(null, WakeIpc.MSG_AUDIO)
            msg.data = Bundle().apply { putShortArray(WakeIpc.KEY_PCM, frame) }
            msg.replyTo = fromWake
            remote.send(msg)
        } catch (_: Exception) {
        }
    }

    /** Reader died. Drop the recorder and try again while listening should stay on. */
    private fun failMic(gen: Int) {
        main.post {
            if (gen != micGen) return@post
            releaseMic()
            scheduleMicRetry()
        }
    }

    private fun scheduleMicRetry() {
        if (mode == Mode.IDLE) return
        if (!micGranted()) {
            channel.invokeMethod("onStatus", "需要麦克风权限才能唤醒或说话")
            return
        }
        micRetries += 1
        if (micRetries >= 3) {
            channel.invokeMethod("onStatus", "无法打开麦克风")
            return
        }
        val gen = sessionGen
        val delay = 400L * micRetries
        channel.invokeMethod("onStatus", "正在打开麦克风")
        main.postDelayed({
            if (gen != sessionGen || mode == Mode.IDLE) return@postDelayed
            if (!micGranted()) return@postDelayed
            startLocalMic()
        }, delay)
    }

    private fun releaseMic() {
        micGen += 1
        val thread = micThread
        micThread = null
        val old = recorder
        recorder = null
        try {
            old?.stop()
        } catch (_: Exception) {
        }
        try {
            old?.release()
        } catch (_: Exception) {
        }
        try {
            thread?.join(200)
        } catch (_: Exception) {
        }
    }

    private fun bindWake() {
        if (bound) return
        try {
            val intent = Intent().setClassName(activity.packageName, WakeIpc.SERVICE)
            val ok = activity.bindService(intent, conn, Context.BIND_AUTO_CREATE)
            if (!ok) scheduleRestart()
        } catch (_: Throwable) {
            scheduleRestart()
        }
    }

    private fun scheduleRestart() {
        if (mode == Mode.IDLE) return
        if (restarts >= MAX_RESTARTS) {
            channel.invokeMethod("onStatus", "本机唤醒进程已退出，时钟仍可用")
            return
        }
        restarts += 1
        val gen = sessionGen
        val delay = 700L * restarts
        main.postDelayed({
            if (gen != sessionGen || mode == Mode.IDLE) return@postDelayed
            try {
                activity.unbindService(conn)
            } catch (_: Exception) {
            }
            bound = false
            wakeMessenger = null
            bindWake()
        }, delay)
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
            scheduleRestart()
        }
    }

    fun stop() {
        sessionGen += 1
        mode = Mode.IDLE
        pending = null
        awaitingPermission = false
        restarts = 0
        micRetries = 0
        ClockTts.stop()
        releaseMic()
        tellWake(WakeIpc.MSG_STOP)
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
    }
}
