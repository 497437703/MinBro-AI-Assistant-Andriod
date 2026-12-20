package cn.wumin.clock

import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.k2fsa.sherpa.onnx.FeatureConfig
import com.k2fsa.sherpa.onnx.KeywordSpotter
import com.k2fsa.sherpa.onnx.KeywordSpotterConfig
import com.k2fsa.sherpa.onnx.OnlineModelConfig
import com.k2fsa.sherpa.onnx.OnlineRecognizer
import com.k2fsa.sherpa.onnx.OnlineRecognizerConfig
import com.k2fsa.sherpa.onnx.OnlineStream
import com.k2fsa.sherpa.onnx.OnlineTransducerModelConfig

/**
 * On-device Chinese wake + ASR. Lives only in the `:wake` process.
 * JNI is first touched from [WakeService], never from Application or
 * [MainActivity.onCreate]. A native crash here kills `:wake`, not 时钟.
 */
object SherpaVoice {
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var jniLoaded = false

    @Volatile
    private var jniFailed = false

    @Volatile
    private var kwsFailed = false

    @Volatile
    private var asrFailed = false

    private var kws: KeywordSpotter? = null
    private var asr: OnlineRecognizer? = null
    private var kwsStream: OnlineStream? = null
    private var asrStream: OnlineStream? = null
    private var recorder: AudioRecord? = null

    @Volatile
    private var running = false

    @Volatile
    private var mode = Mode.IDLE

    private var keywords = "x iǎo zh ì @小智"
    private var lastPartial = ""
    private var lastPartialAt = 0L

    /** Commit dictation after this much quiet time, even if sherpa endpoint does not fire. */
    private const val silenceCommitMs = 900L
    private var onWake: (() -> Unit)? = null
    private var onSpeech: ((String, Boolean) -> Unit)? = null
    private var onStatus: ((String) -> Unit)? = null

    private enum class Mode { IDLE, WAKE, CONVERSE }

    fun modelsPresent(context: Context): Boolean {
        return try {
            context.assets.open("sherpa/kws/encoder.onnx").close()
            true
        } catch (_: Exception) {
            false
        }
    }

    @Synchronized
    fun available(context: Context): Boolean {
        return ensureKws(context)
    }

    @Synchronized
    fun availableAsr(context: Context): Boolean {
        return ensureAsr(context)
    }

    @Synchronized
    fun startWake(
        context: Context,
        encodedKeywords: String,
        onWake: () -> Unit,
        onStatus: (String) -> Unit,
    ): Boolean {
        this.onWake = onWake
        this.onStatus = onStatus
        this.onSpeech = null
        if (!ensureKws(context)) return false
        this.keywords = encodedKeywords.ifBlank { "x iǎo zh ì @小智" }
        mode = Mode.WAKE
        lastPartial = ""
        rebuildStreams()
        return startMic(context)
    }

    @Synchronized
    fun startConversation(
        context: Context,
        onSpeech: (String, Boolean) -> Unit,
        onStatus: (String) -> Unit,
    ): Boolean {
        this.onSpeech = onSpeech
        this.onStatus = onStatus
        this.onWake = null
        if (!ensureAsr(context)) return false
        mode = Mode.CONVERSE
        lastPartial = ""
        lastPartialAt = 0L
        rebuildStreams()
        return startMic(context)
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
        jniLoaded = false
        kwsFailed = false
        asrFailed = false
    }

    private fun loadJni(): Boolean {
        if (jniLoaded) return true
        if (jniFailed) return false
        return try {
            System.loadLibrary("onnxruntime")
            System.loadLibrary("onnxruntime4j_jni")
            System.loadLibrary("sherpa-onnx-c-api")
            System.loadLibrary("sherpa-onnx-cxx-api")
            System.loadLibrary("sherpa-onnx-jni")
            jniLoaded = true
            true
        } catch (error: Throwable) {
            jniFailed = true
            onStatus?.let { cb -> main.post { cb("本机唤醒库未能加载，时钟仍可用") } }
            false
        }
    }

    private fun ensureKws(context: Context): Boolean {
        if (kws != null) return true
        if (kwsFailed || !loadJni()) return false
        return try {
            val assets = context.applicationContext.assets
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
            kws != null
        } catch (error: Throwable) {
            kwsFailed = true
            kws = null
            onStatus?.let { cb -> main.post { cb("本机唤醒模型未能加载，时钟仍可用") } }
            false
        }
    }

    private fun ensureAsr(context: Context): Boolean {
        if (asr != null) return true
        if (asrFailed || !loadJni()) return false
        return try {
            val assets = context.applicationContext.assets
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
            asr != null
        } catch (error: Throwable) {
            asrFailed = true
            asr = null
            onStatus?.let { cb -> main.post { cb("本机听写模型未能加载，时钟仍可用") } }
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

    private fun startMic(context: Context): Boolean {
        val existing = recorder
        if (running && existing != null &&
            existing.recordingState == AudioRecord.RECORDSTATE_RECORDING
        ) {
            return true
        }
        val sampleRate = 16000
        val minBuf = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBuf <= 0) {
            onStatus?.let { cb -> main.post { cb("无法打开麦克风") } }
            return false
        }
        val buf = (minBuf * 2).coerceAtLeast(sampleRate / 5 * 2)
        val rec = try {
            AudioRecord(
                MediaRecorder.AudioSource.MIC,
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                buf,
            )
        } catch (_: Throwable) {
            onStatus?.let { cb -> main.post { cb("无法打开麦克风") } }
            return false
        }
        if (rec.state != AudioRecord.STATE_INITIALIZED) {
            rec.release()
            onStatus?.let { cb -> main.post { cb("无法打开麦克风") } }
            return false
        }
        recorder = rec
        running = true
        try {
            rec.startRecording()
        } catch (_: Throwable) {
            running = false
            rec.release()
            recorder = null
            onStatus?.let { cb -> main.post { cb("无法打开麦克风") } }
            return false
        }
        if (rec.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            running = false
            rec.release()
            recorder = null
            onStatus?.let { cb -> main.post { cb("无法打开麦克风") } }
            return false
        }
        Thread({ loop(sampleRate) }, "clock-sherpa").apply { isDaemon = true }.start()
        return true
    }

    private fun loop(sampleRate: Int) {
        val shortBuf = ShortArray(sampleRate / 10)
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
                    val now = SystemClock.elapsedRealtime()
                    if (text.isNotEmpty() && text != lastPartial) {
                        lastPartial = text
                        lastPartialAt = now
                        main.post { onSpeech?.invoke(text, false) }
                    }
                    val endpoint = recognizer.isEndpoint(stream)
                    val quiet = lastPartial.isNotEmpty() &&
                        lastPartialAt > 0L &&
                        now - lastPartialAt >= silenceCommitMs
                    if (endpoint || quiet) {
                        val finalText = if (text.isNotEmpty()) text else lastPartial
                        recognizer.reset(stream)
                        lastPartial = ""
                        lastPartialAt = 0L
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
