package cn.wumin.clock

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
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
    private val waiters = mutableListOf<(Boolean) -> Unit>()
    private var onDone: (() -> Unit)? = null

    fun speak(context: Context, text: String, done: () -> Unit) {
        val spoken = text.trim()
        if (spoken.isEmpty()) {
            done()
            return
        }
        main.post {
            ensure(context) { ok ->
                if (!ok) {
                    done()
                    return@ensure
                }
                val engine = tts
                if (engine == null) {
                    done()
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
                if (status != TextToSpeech.SUCCESS) finish()
            }
        }
    }

    fun stop() {
        main.post {
            try {
                tts?.stop()
            } catch (_: Exception) {
            }
            finish()
        }
    }

    fun release() {
        main.post {
            finish()
            try {
                tts?.shutdown()
            } catch (_: Exception) {
            }
            tts = null
            ready = false
            failed = false
            starting = false
            waiters.clear()
        }
    }

    private fun finish() {
        val cb = onDone
        onDone = null
        cb?.invoke()
    }

    private fun ensure(context: Context, done: (Boolean) -> Unit) {
        if (ready && tts != null) {
            done(true)
            return
        }
        if (failed) {
            done(false)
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
                        flushWaiters(false)
                        return@post
                    }
                    val engine = tts
                    if (engine == null) {
                        failed = true
                        flushWaiters(false)
                        return@post
                    }
                    val lang = engine.setLanguage(Locale.CHINA)
                    if (lang == TextToSpeech.LANG_MISSING_DATA ||
                        lang == TextToSpeech.LANG_NOT_SUPPORTED
                    ) {
                        engine.setLanguage(Locale.CHINESE)
                    }
                    engine.setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build(),
                    )
                    flushWaiters(true)
                }
            }
        } catch (_: Throwable) {
            starting = false
            failed = true
            flushWaiters(false)
        }
    }

    private fun flushWaiters(ok: Boolean) {
        val list = waiters.toList()
        waiters.clear()
        for (cb in list) cb(ok)
    }
}
