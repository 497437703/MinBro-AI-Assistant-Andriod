package cn.wumin.clock

import android.content.Context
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
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.math.sqrt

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
    private val audio = ArrayBlockingQueue<ShortArray>(12)
    private var loopThread: Thread? = null

    @Volatile
    private var running = false

    @Volatile
    private var mode = Mode.IDLE

    private var keywords = "x iǎo zh ì @小智"
    private var lastPartial = ""
    private var micSilenceMs = 0
    private var sincePeakMs = 0
    private var unchangedMs = 0
    private var utteranceMs = 0
    private var noiseFloor = 0f
    private var noisePrimed = false
    private var ambientHint = 0f
    private var speechPeak = 0f
    private var loopGen = 0

    /**
     * Prefer the sherpa endpoint. Trailing silence is relative to this
     * utterance. If the endpoint never fires, commit after several seconds
     * without new text, or at a hard cap.
     */
    private const val silenceCommitMs = 2400
    private const val endpointBackupMs = 4500
    private const val transcriptBackupMs = 8000
    private const val utteranceCapMs = 20000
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
        return ensureLoop()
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
        micSilenceMs = 0
        sincePeakMs = 0
        unchangedMs = 0
        utteranceMs = 0
        noiseFloor = 0f
        noisePrimed = false
        ambientHint = 0f
        speechPeak = 0f
        rebuildStreams()
        return ensureLoop()
    }

    /** PCM from the UI process. This process does not open the microphone. */
    fun pushPcm(frame: ShortArray) {
        if (!running || mode == Mode.IDLE || frame.isEmpty()) return
        if (!audio.offer(frame)) {
            audio.poll()
            audio.offer(frame)
        }
    }

    @Synchronized
    fun stop() {
        running = false
        loopGen += 1
        mode = Mode.IDLE
        audio.clear()
        val thread = loopThread
        loopThread = null
        try {
            thread?.join(1500)
        } catch (_: Exception) {
        }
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

    private fun ensureLoop(): Boolean {
        running = true
        if (loopThread?.isAlive == true) return true
        val gen = loopGen
        val thread = Thread({ loop(gen) }, "clock-sherpa")
        thread.isDaemon = true
        loopThread = thread
        thread.start()
        return true
    }

    private fun loop(gen: Int) {
        val sampleRate = 16000
        while (running && gen == loopGen) {
            val frame = try {
                audio.poll(200, TimeUnit.MILLISECONDS)
            } catch (_: InterruptedException) {
                continue
            } ?: continue
            if (frame.isEmpty() || gen != loopGen) continue
            val n = frame.size
            val samples = FloatArray(n) { frame[it] / 32768.0f }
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
                    val frameMs = (n * 1000 / sampleRate).coerceAtLeast(1)
                    if (text.isNotEmpty() && text != lastPartial) {
                        lastPartial = text
                        unchangedMs = 0
                        utteranceMs += frameMs
                        main.post { onSpeech?.invoke(text, false) }
                    } else if (text.isNotEmpty() || lastPartial.isNotEmpty()) {
                        unchangedMs += frameMs
                        utteranceMs += frameMs
                    }
                    val energy = rms(samples, n)
                    noteEnergy(energy, frameMs)
                    val finalText = if (text.isNotEmpty()) text else lastPartial
                    val endpoint = recognizer.isEndpoint(stream)
                    val trailing = micSilenceMs >= silenceCommitMs && finalText.isNotEmpty()
                    val backup = sincePeakMs >= endpointBackupMs && finalText.isNotEmpty()
                    val staleText = unchangedMs >= transcriptBackupMs && finalText.isNotEmpty()
                    val capped = utteranceMs >= utteranceCapMs && finalText.isNotEmpty()
                    if ((endpoint || trailing || backup || staleText || capped) &&
                        finalText.isNotEmpty()
                    ) {
                        recognizer.reset(stream)
                        lastPartial = ""
                        micSilenceMs = 0
                        sincePeakMs = 0
                        unchangedMs = 0
                        utteranceMs = 0
                        speechPeak = 0f
                        main.post { onSpeech?.invoke(finalText, true) }
                    }
                }
                Mode.IDLE -> {}
            }
        }
    }

    private fun noteEnergy(energy: Float, frameMs: Int) {
        // The floor may rise. A value that only falls turns later quiet
        // speech into a fake peak.
        if (!noisePrimed) {
            // The first frame is often speech. Do not lock that in as the room.
            noisePrimed = true
            ambientHint = energy
        } else if (noiseFloor <= 0f) {
            if (energy < ambientHint * 0.7f) {
                noiseFloor = energy.coerceAtLeast(0.001f)
            } else if (energy < ambientHint) {
                ambientHint = energy
            }
        } else {
            val follow = if (energy < noiseFloor) 0.2f else 0.01f
            noiseFloor += (energy - noiseFloor) * follow
        }
        val room = noiseFloor.coerceAtLeast(0.001f)
        if (speechPeak <= 0f) {
            // Do not treat the room itself as speech.
            if (energy > room * 2.5f) speechPeak = energy
        } else if (energy >= speechPeak) {
            speechPeak = energy
        } else {
            // Follow the current voice down so an old shout is not the bar.
            speechPeak += (energy - speechPeak) * 0.08f
            if (speechPeak < room * 1.5f) speechPeak = 0f
        }
        val speaking = speechPeak > room * 2f && energy > maxOf(speechPeak * 0.55f, room * 1.8f)
        if (speaking) {
            micSilenceMs = 0
            sincePeakMs = 0
            return
        }
        val nearRoom = energy <= room * 1.8f
        val heardSpeech = speechPeak > room * 2f || micSilenceMs > 0 || sincePeakMs > 0
        if (nearRoom && heardSpeech) {
            micSilenceMs += frameMs
            sincePeakMs += frameMs
        } else {
            // Still above the room, or no speech yet: do not end the utterance.
            micSilenceMs = 0
            sincePeakMs = 0
        }
    }

    private fun rms(samples: FloatArray, n: Int): Float {
        if (n <= 0) return 0f
        val count = n.coerceAtMost(samples.size)
        var sum = 0.0
        for (i in 0 until count) {
            val sample = samples[i]
            sum += sample * sample
        }
        return sqrt(sum / count).toFloat()
    }
}
