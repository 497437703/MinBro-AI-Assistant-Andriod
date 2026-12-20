package cn.wumin.clock

import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import com.k2fsa.sherpa.onnx.FeatureConfig
import com.k2fsa.sherpa.onnx.KeywordSpotter
import com.k2fsa.sherpa.onnx.KeywordSpotterConfig
import com.k2fsa.sherpa.onnx.OnlineModelConfig
import com.k2fsa.sherpa.onnx.OnlineRecognizer
import com.k2fsa.sherpa.onnx.OnlineRecognizerConfig
import com.k2fsa.sherpa.onnx.OnlineStream
import com.k2fsa.sherpa.onnx.OnlineTransducerModelConfig

/**
 * Bundled on-device wake + ASR. JNI ([KeywordSpotter] / [OnlineRecognizer])
 * is first touched here — never from Application or [MainActivity.onCreate].
 */
object SherpaVoice {
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var loaded = false

    @Volatile
    private var loadFailed = false

    private var kws: KeywordSpotter? = null
    private var asr: OnlineRecognizer? = null
    private var kwsStream: OnlineStream? = null
    private var asrStream: OnlineStream? = null
    private var recorder: AudioRecord? = null

    @Volatile
    private var running = false

    @Volatile
    private var mode = Mode.IDLE

    private var keywords = "x iǎo zhì @小智"
    private var onWake: (() -> Unit)? = null
    private var onSpeech: ((String, Boolean) -> Unit)? = null
    private var onStatus: ((String) -> Unit)? = null

    private enum class Mode { IDLE, WAKE, CONVERSE }

    @Synchronized
    fun available(context: Context): Boolean {
        return ensure(context)
    }

    @Synchronized
    fun startWake(
        context: Context,
        encodedKeywords: String,
        onWake: () -> Unit,
        onStatus: (String) -> Unit,
    ): Boolean {
        if (!ensure(context)) return false
        this.keywords = encodedKeywords.ifBlank { "x iǎo zhì @小智" }
        this.onWake = onWake
        this.onStatus = onStatus
        this.onSpeech = null
        mode = Mode.WAKE
        rebuildStreams()
        startMic(context)
        return true
    }

    @Synchronized
    fun startConversation(
        context: Context,
        onSpeech: (String, Boolean) -> Unit,
        onStatus: (String) -> Unit,
    ): Boolean {
        if (!ensure(context)) return false
        this.onSpeech = onSpeech
        this.onStatus = onStatus
        this.onWake = null
        mode = Mode.CONVERSE
        rebuildStreams()
        startMic(context)
        return true
    }

    @Synchronized
    fun stop() {
        running = false
        mode = Mode.IDLE
        try {
            recorder?.stop()
        } catch (_: Exception) {
        }
        try {
            recorder?.release()
        } catch (_: Exception) {
        }
        recorder = null
        kwsStream?.release()
        asrStream?.release()
        kwsStream = null
        asrStream = null
    }

    @Synchronized
    fun release() {
        stop()
        kws?.release()
        asr?.release()
        kws = null
        asr = null
        loaded = false
    }

    private fun ensure(context: Context): Boolean {
        if (loaded) return kws != null
        if (loadFailed) return false
        return try {
            val app = context.applicationContext
            val assets = app.assets
            kws = KeywordSpotter(
                assetManager = assets,
                config = KeywordSpotterConfig(
                    featConfig = FeatureConfig(sampleRate = 16000, featureDim = 80),
                    modelConfig = OnlineModelConfig(
                        transducer = OnlineTransducerModelConfig(
                            encoder = "sherpa/kws/encoder.onnx",
                            decoder = "sherpa/kws/decoder.onnx",
                            joiner = "sherpa/kws/joiner.onnx",
                        ),
                        tokens = "sherpa/kws/tokens.txt",
                        numThreads = 1,
                        debug = false,
                        provider = "cpu",
                        modelType = "zipformer2",
                    ),
                    keywordsFile = "sherpa/kws/keywords.txt",
                    keywordsThreshold = 0.25f,
                    keywordsScore = 1.5f,
                ),
            )
            asr = OnlineRecognizer(
                assetManager = assets,
                config = OnlineRecognizerConfig(
                    featConfig = FeatureConfig(sampleRate = 16000, featureDim = 80),
                    modelConfig = OnlineModelConfig(
                        transducer = OnlineTransducerModelConfig(
                            encoder = "sherpa/asr/encoder.onnx",
                            decoder = "sherpa/asr/decoder.onnx",
                            joiner = "sherpa/asr/joiner.onnx",
                        ),
                        tokens = "sherpa/asr/tokens.txt",
                        numThreads = 1,
                        debug = false,
                        provider = "cpu",
                        modelType = "zipformer",
                    ),
                    enableEndpoint = true,
                ),
            )
            loaded = true
            kws != null
        } catch (error: Throwable) {
            loadFailed = true
            loaded = true
            kws = null
            asr = null
            onStatus?.let { cb -> main.post { cb("本机唤醒模型未能加载：${error.message}") } }
            false
        }
    }

    private fun rebuildStreams() {
        kwsStream?.release()
        asrStream?.release()
        kwsStream = try {
            kws?.createStream(keywords)
        } catch (_: Exception) {
            kws?.createStream()
        }
        asrStream = asr?.createStream()
    }

    private fun startMic(context: Context) {
        if (running && recorder != null) return
        val sampleRate = 16000
        val minBuf = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        val buf = (minBuf * 2).coerceAtLeast(sampleRate / 5 * 2)
        val rec = AudioRecord(
            MediaRecorder.AudioSource.MIC,
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
            buf,
        )
        if (rec.state != AudioRecord.STATE_INITIALIZED) {
            rec.release()
            onStatus?.let { cb -> main.post { cb("无法打开麦克风") } }
            return
        }
        recorder = rec
        running = true
        rec.startRecording()
        Thread({ loop(sampleRate) }, "clock-sherpa").apply { isDaemon = true }.start()
    }

    private fun loop(sampleRate: Int) {
        val shortBuf = ShortArray(sampleRate / 10)
        var lastPartial = ""
        while (running) {
            val rec = recorder ?: break
            val n = rec.read(shortBuf, 0, shortBuf.size)
            if (n <= 0) continue
            val samples = FloatArray(n) { shortBuf[it] / 32768.0f }
            when (mode) {
                Mode.WAKE -> {
                    val stream = kwsStream ?: continue
                    val spotter = kws ?: continue
                    stream.acceptWaveform(samples, sampleRate)
                    while (spotter.isReady(stream)) {
                        spotter.decode(stream)
                        val hit = spotter.getResult(stream).keyword
                        if (hit.isNotBlank()) {
                            spotter.reset(stream)
                            main.post { onWake?.invoke() }
                        }
                    }
                }
                Mode.CONVERSE -> {
                    val stream = asrStream ?: continue
                    val recognizer = asr ?: continue
                    stream.acceptWaveform(samples, sampleRate)
                    while (recognizer.isReady(stream)) {
                        recognizer.decode(stream)
                    }
                    val text = recognizer.getResult(stream).text.trim()
                    if (text.isNotEmpty() && text != lastPartial) {
                        lastPartial = text
                        main.post { onSpeech?.invoke(text, false) }
                    }
                    if (recognizer.isEndpoint(stream)) {
                        val finalText = recognizer.getResult(stream).text.trim()
                        recognizer.reset(stream)
                        lastPartial = ""
                        if (finalText.isNotEmpty()) {
                            main.post { onSpeech?.invoke(finalText, true) }
                        }
                    }
                }
                Mode.IDLE -> {}
            }
        }
    }
}
