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
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Wake and hands-free conversation after Dart asks. SpeechRecognizer if the
 * panel has it; otherwise bundled sherpa-onnx (loaded on first startWake).
 */
class VoiceBridge(
    private val activity: FlutterActivity,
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

    private enum class Mode { IDLE, WAKE, CONVERSE }
    private enum class Engine { NONE, SPEECH, SHERPA }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)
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
            "stop" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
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
            stopRecognizer()
            SherpaVoice.stop()
            mode = next
            restart = next != Mode.IDLE
            Thread({
                val ready = try {
                    if (next == Mode.WAKE) {
                        SherpaVoice.available(activity)
                    } else {
                        SherpaVoice.availableAsr(activity)
                    }
                } catch (_: Throwable) {
                    false
                }
                main.post {
                    if (!restart || mode != next) return@post
                    if (ready) {
                        engine = Engine.SHERPA
                        startSherpa(next)
                        return@post
                    }
                    if (SpeechRecognizer.isRecognitionAvailable(activity)) {
                        engine = Engine.SPEECH
                        if (recognizer == null) {
                            recognizer = SpeechRecognizer.createSpeechRecognizer(activity)
                            recognizer?.setRecognitionListener(this)
                        }
                        listen()
                        return@post
                    }
                    engine = Engine.NONE
                    channel.invokeMethod("onStatus", "这台系统没有语音识别，请点按输入文字")
                }
            }, "clock-voice-start").apply { isDaemon = true }.start()
        }
    }

    private fun startSherpa(next: Mode) {
        val ok = if (next == Mode.WAKE) {
            SherpaVoice.startWake(
                activity,
                encoded,
                onWake = { channel.invokeMethod("onWake", null) },
                onStatus = { channel.invokeMethod("onStatus", it) },
            )
        } else {
            SherpaVoice.startConversation(
                activity,
                onSpeech = { text, isFinal ->
                    channel.invokeMethod(
                        "onSpeech",
                        mapOf("text" to text, "final" to isFinal),
                    )
                },
                onStatus = { channel.invokeMethod("onStatus", it) },
            )
        }
        if (!ok) {
            channel.invokeMethod("onStatus", "本机唤醒未能启动，请点按输入")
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
            channel.invokeMethod("onStatus", "无法开始听写：${error.message}")
        }
    }

    fun stop() {
        restart = false
        mode = Mode.IDLE
        engine = Engine.NONE
        SherpaVoice.stop()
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
        SherpaVoice.release()
        main.post {
            recognizer?.destroy()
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
