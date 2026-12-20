package cn.wumin.clock

import android.content.Context
import android.content.res.AssetFileDescriptor
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.io.File
import java.util.Locale
import java.util.UUID

/**
 * System TTS in the UI process. Created on first [speak], never from
 * Application or class init. STREAM_MUSIC so this panel can hear it.
 *
 * Playback runs until the player finishes. A timer only abandons a request
 * that never starts or stops advancing. [stop] completes the pending future.
 */
object ClockTts {
    private val main = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    private var ready = false
    private var failed = false
    private var starting = false
    private val waiters = mutableListOf<(Boolean, Boolean) -> Unit>()
    private var chinese = false
    private var onDone: (() -> Unit)? = null
    private var speakToken = 0
    private var speakStarted = false
    private var player: MediaPlayer? = null
    private var playToken = 0
    private var playCallback: ((Int) -> Unit)? = null

    fun speak(context: Context, text: String, timeoutMs: Int, done: () -> Unit) {
        val spoken = text.trim()
        if (spoken.isEmpty()) {
            done()
            return
        }
        main.post {
            stopEngine()
            val previous = onDone
            onDone = null
            speakToken += 1
            val token = speakToken
            speakStarted = false
            previous?.invoke()
            if (token != speakToken) return@post
            // Stored before engine setup so stop() or a newer speak() can finish it.
            onDone = done
            ensure(context) { ok, zh ->
                if (token != speakToken) return@ensure
                if (!ok || !zh || tts == null) {
                    playCue(context) { finishSpeak(token) }
                    return@ensure
                }
                val engine = tts ?: return@ensure
                val id = UUID.randomUUID().toString()
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {
                        if (token == speakToken) speakStarted = true
                    }

                    override fun onDone(utteranceId: String?) {
                        main.post { finishSpeak(token) }
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        main.post { finishSpeak(token) }
                    }
                })
                val params = Bundle()
                params.putString(TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID, id)
                params.putInt(TextToSpeech.Engine.KEY_PARAM_STREAM, AudioManager.STREAM_MUSIC)
                val clipped = if (spoken.length > 3900) spoken.substring(0, 3900) else spoken
                val status = engine.speak(clipped, TextToSpeech.QUEUE_FLUSH, params, id)
                if (status != TextToSpeech.SUCCESS) {
                    playCue(context) { finishSpeak(token) }
                    return@ensure
                }
                val startWait = timeoutMs.coerceIn(1000, 8000).toLong()
                main.postDelayed({
                    if (token != speakToken || speakStarted) return@postDelayed
                    stopEngine()
                    finishSpeak(token)
                }, startWait)
                val maxWait = (8000L + spoken.length * 450L).coerceAtMost(90000L)
                main.postDelayed({
                    if (token != speakToken) return@postDelayed
                    stopEngine()
                    finishSpeak(token)
                }, maxWait)
            }
        }
    }

    fun playCue(context: Context, done: () -> Unit) {
        playPrepared(context, done)
    }

    /** 1 finished, 0 failed or stalled, -1 stopped. Does not cut a playing file. */
    fun playMp3(context: Context, bytes: ByteArray, done: (Int) -> Unit) {
        main.post {
            val token = beginPlay(done)
            val file = File(context.cacheDir, "doubao-reply.mp3")
            try {
                file.writeBytes(bytes)
            } catch (_: Throwable) {
                completePlay(token, 0)
                return@post
            }
            if (!startFile(file.absolutePath, token)) {
                completePlay(token, 0)
                return@post
            }
            player?.setOnCompletionListener { completePlay(token, 1) }
            player?.setOnErrorListener { _, _, _ ->
                completePlay(token, 0)
                true
            }
            watchPlayback(token)
        }
    }

    fun stop() {
        main.post {
            stopEngine()
            finishSpeak(speakToken)
            completePlay(playToken, -1)
        }
    }

    fun release() {
        main.post {
            finishSpeak(speakToken)
            completePlay(playToken, -1)
            try {
                tts?.shutdown()
            } catch (_: Exception) {
            }
            tts = null
            ready = false
            failed = false
            chinese = false
            starting = false
            waiters.clear()
        }
    }

    private fun stopEngine() {
        try {
            tts?.stop()
        } catch (_: Exception) {
        }
    }

    private fun finishSpeak(token: Int) {
        if (token != speakToken) return
        speakToken += 1
        speakStarted = false
        val cb = onDone
        onDone = null
        cb?.invoke()
    }

    /** Finish the previous playback, release its player, then own [done]. */
    private fun beginPlay(done: (Int) -> Unit): Int {
        if (player != null || playCallback != null) {
            completePlay(playToken, -1)
        }
        playToken += 1
        playCallback = done
        return playToken
    }

    private fun ensure(context: Context, done: (Boolean, Boolean) -> Unit) {
        if (ready && tts != null) {
            done(true, chinese)
            return
        }
        if (failed) {
            done(false, false)
            return
        }
        waiters.add(done)
        if (starting) return
        starting = true
        try {
            tts = TextToSpeech(context.applicationContext) { status ->
                main.post {
                    starting = false
                    ready = status == TextToSpeech.SUCCESS
                    if (!ready) {
                        failed = true
                        flushWaiters(false, false)
                        return@post
                    }
                    val engine = tts
                    if (engine == null) {
                        failed = true
                        flushWaiters(false, false)
                        return@post
                    }
                    val china = engine.setLanguage(Locale.CHINA)
                    var supported = china != TextToSpeech.LANG_MISSING_DATA &&
                        china != TextToSpeech.LANG_NOT_SUPPORTED
                    if (!supported) {
                        val zh = engine.setLanguage(Locale.CHINESE)
                        supported = zh != TextToSpeech.LANG_MISSING_DATA &&
                            zh != TextToSpeech.LANG_NOT_SUPPORTED
                    }
                    chinese = supported
                    engine.setAudioAttributes(mediaAttrs())
                    flushWaiters(true, chinese)
                }
            }
        } catch (_: Throwable) {
            starting = false
            failed = true
            flushWaiters(false, false)
        }
    }

    private fun flushWaiters(ok: Boolean, zh: Boolean) {
        val list = waiters.toList()
        waiters.clear()
        for (cb in list) cb(ok, zh)
    }

    private fun mediaAttrs(): AudioAttributes {
        return AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .setLegacyStreamType(AudioManager.STREAM_MUSIC)
            .build()
    }

    private fun completePlay(token: Int, code: Int) {
        if (token != playToken) return
        playToken += 1
        val cb = playCallback
        playCallback = null
        val current = player
        player = null
        if (current != null) {
            try {
                current.setOnCompletionListener(null)
            } catch (_: Exception) {
            }
            try {
                current.stop()
            } catch (_: Exception) {
            }
            try {
                current.release()
            } catch (_: Exception) {
            }
        }
        cb?.invoke(code)
    }

    private fun startFile(path: String, token: Int): Boolean {
        val next = MediaPlayer()
        try {
            next.setAudioAttributes(mediaAttrs())
            next.setDataSource(path)
            next.prepare()
            if (token != playToken) {
                next.release()
                return false
            }
            player = next
            next.start()
            return true
        } catch (_: Throwable) {
            try {
                next.release()
            } catch (_: Exception) {
            }
            if (player == next) player = null
            return false
        }
    }

    /**
     * Attributes are set before prepare. [MediaPlayer.create] already prepares,
     * so it is not used here. A failed setup releases the player.
     */
    private fun playPrepared(context: Context, done: () -> Unit) {
        main.post {
            val token = beginPlay { done() }
            val next = MediaPlayer()
            var fd: AssetFileDescriptor? = null
            try {
                next.setAudioAttributes(mediaAttrs())
                fd = context.applicationContext.resources.openRawResourceFd(R.raw.chime)
                next.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length)
                fd.close()
                fd = null
                next.prepare()
                if (token != playToken) {
                    next.release()
                    return@post
                }
                player = next
                next.setOnCompletionListener { completePlay(token, 1) }
                next.setOnErrorListener { _, _, _ ->
                    completePlay(token, 0)
                    true
                }
                next.start()
                watchPlayback(token)
            } catch (_: Throwable) {
                try {
                    fd?.close()
                } catch (_: Exception) {
                }
                try {
                    next.release()
                } catch (_: Exception) {
                }
                if (player == next) player = null
                completePlay(token, 0)
            }
        }
    }

    private fun watchPlayback(token: Int) {
        var lastPos = -1
        var stalledMs = 0
        fun tick() {
            main.postDelayed({
                if (token != playToken) return@postDelayed
                val current = player ?: return@postDelayed
                val pos = try {
                    current.currentPosition
                } catch (_: Throwable) {
                    -1
                }
                if (pos == lastPos) {
                    stalledMs += 1000
                    if (stalledMs >= 8000) {
                        completePlay(token, 0)
                        return@postDelayed
                    }
                } else {
                    stalledMs = 0
                    lastPos = pos
                }
                tick()
            }, 1000)
        }
        tick()
    }
}
