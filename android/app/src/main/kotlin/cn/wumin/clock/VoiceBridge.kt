package cn.wumin.clock

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.app.Activity
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Wake and hands-free conversation via the system [SpeechRecognizer] only.
 * Bundled sherpa-onnx JNI is not loaded here: those .so files are 16 KB
 * ELF-aligned and SIGSEGV on this Android 8.1 4 KB-page panel.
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
    private var restart = false

    private enum class Mode { IDLE, WAKE, CONVERSE }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(speechAvailable())
            "startWake" -> {
                phrase = call.argument<String>("phrase") ?: "小智"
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
            "stop" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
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
            try {
                stopRecognizer()
                mode = next
                restart = next != Mode.IDLE
                if (!speechAvailable()) {
                    channel.invokeMethod("onStatus", "本机没有语音识别，时钟仍可用")
                    return@post
                }
                if (recognizer == null) {
                    recognizer = SpeechRecognizer.createSpeechRecognizer(activity)
                    recognizer?.setRecognitionListener(this)
                }
                listen()
            } catch (error: Throwable) {
                restart = false
                mode = Mode.IDLE
                channel.invokeMethod("onStatus", "语音未能启动，时钟仍可用")
            }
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
        } catch (error: Exception) {
            channel.invokeMethod("onStatus", "无法开始听写，时钟仍可用")
        }
    }

    fun stop() {
        restart = false
        mode = Mode.IDLE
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
        if (restart && mode != Mode.IDLE) {
            main.postDelayed({ if (mode != Mode.IDLE) listen() }, 600)
        }
    }

    override fun onResults(results: Bundle?) {
        handleResults(results, isFinal = true)
        if (restart && mode != Mode.IDLE) {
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
