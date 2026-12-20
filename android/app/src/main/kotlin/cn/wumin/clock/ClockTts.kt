package cn.wumin.clock

import android.content.Context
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
    private var player: MediaPlayer? = null
    private var playToken = 0

    fun speak(context: Context, text: String, timeoutMs: Int, done: () -> Unit) {
        val spoken = text.trim()
        if (spoken.isEmpty()) {
            done()
            return
        }
        main.post {
            ensure(context) { ok, chinese ->
                if (!ok || !chinese) {
                    playCue(context, done)
                    return@ensure
                }
                val engine = tts
                if (engine == null) {
                    playCue(context, done)
                    return@ensure
                }
                onDone?.invoke()
                onDone = done
                val id = UUID.randomUUID().toString()
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}
                    override fun onDone(utteranceId: String?) {
                        main.post { finish() }
                    }
                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        main.post { finish() }
                    }
                })
                val params = Bundle()
                params.putString(TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID, id)
                params.putInt(TextToSpeech.Engine.KEY_PARAM_STREAM, AudioManager.STREAM_MUSIC)
                val clipped = if (spoken.length > 3900) spoken.substring(0, 3900) else spoken
                val status = engine.speak(clipped, TextToSpeech.QUEUE_FLUSH, params, id)
                if (status != TextToSpeech.SUCCESS) {
                    onDone = null
                    playCue(context, done)
                    return@ensure
                }
                val wait = timeoutMs.coerceIn(1000, 12000).toLong()
                main.postDelayed({ finish() }, wait)
            }
        }
    }

    fun playCue(context: Context, done: () -> Unit) {
        playRaw(context, R.raw.chime, 2500, done)
    }

    fun playMp3(context: Context, bytes: ByteArray, timeoutMs: Int, done: (Boolean) -> Unit) {
        main.post {
            val file = File(context.cacheDir, "doubao-reply.mp3")
            try {
                file.writeBytes(bytes)
            } catch (_: Throwable) {
                done(false)
                return@post
            }
            val ok = playFile(file.absolutePath)
            if (!ok) {
                done(false)
                return@post
            }
            val token = playToken
            var finished = false
            fun once(success: Boolean) {
                if (finished || token != playToken) return
                finished = true
                releasePlayer()
                done(success)
            }
            player?.setOnCompletionListener { once(true) }
            player?.setOnErrorListener { _, _, _ ->
                once(false)
                true
            }
            main.postDelayed({
                once(true)
            }, timeoutMs.coerceIn(1000, 20000).toLong())
        }
    }

    fun stop() {
        main.post {
            try {
                tts?.stop()
            } catch (_: Exception) {
            }
            releasePlayer()
            finish()
        }
    }

    fun release() {
        main.post {
            finish()
            releasePlayer()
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

    private fun finish() {
        val cb = onDone
        onDone = null
        cb?.invoke()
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

    private fun releasePlayer() {
        playToken += 1
        val current = player
        player = null
        try {
            current?.stop()
        } catch (_: Exception) {
        }
        try {
            current?.release()
        } catch (_: Exception) {
        }
    }

    private fun playFile(path: String): Boolean {
        releasePlayer()
        return try {
            val next = MediaPlayer()
            next.setAudioAttributes(mediaAttrs())
            @Suppress("DEPRECATION")
            next.setAudioStreamType(AudioManager.STREAM_MUSIC)
            next.setDataSource(path)
            next.prepare()
            player = next
            playToken += 1
            next.start()
            true
        } catch (_: Throwable) {
            releasePlayer()
            false
        }
    }

    private fun playRaw(context: Context, resId: Int, timeoutMs: Int, done: () -> Unit) {
        main.post {
            val started = try {
                releasePlayer()
                val next = MediaPlayer.create(context.applicationContext, resId) ?: return@post done()
                next.setAudioAttributes(mediaAttrs())
                @Suppress("DEPRECATION")
                next.setAudioStreamType(AudioManager.STREAM_MUSIC)
                player = next
                playToken += 1
                next.start()
                true
            } catch (_: Throwable) {
                false
            }
            if (!started) {
                done()
                return@post
            }
            val token = playToken
            var finished = false
            fun once() {
                if (finished) return
                finished = true
                if (token == playToken) releasePlayer()
                done()
            }
            player?.setOnCompletionListener { once() }
            player?.setOnErrorListener { _, _, _ ->
                once()
                true
            }
            main.postDelayed({ once() }, timeoutMs.toLong())
        }
    }
}
