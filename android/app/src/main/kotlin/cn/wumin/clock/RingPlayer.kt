package cn.wumin.clock

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.PowerManager

/**
 * Single looping [MediaPlayer] for alarm/timer rings.
 * Created only when a ring starts — never at process launch.
 * Lenovo Smart Display / Android Things often has a silent STREAM_ALARM,
 * so playback uses STREAM_MUSIC with USAGE_MEDIA.
 */
object RingPlayer {
    // Static R.raw refs so resource shrinking cannot drop the bundled rings.
    @Suppress("unused")
    private val keepRaw = intArrayOf(
        R.raw.radar,
        R.raw.ripple,
        R.raw.strings,
        R.raw.alert,
        R.raw.chime,
        R.raw.digital,
        R.raw.marimba,
    )

    @Volatile
    var currentId: String? = null
        private set

    @Volatile
    var isPlaying: Boolean = false
        private set

    private var player: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioManager: AudioManager? = null
    private var restoredVolume: Int? = null

    @Synchronized
    fun start(context: Context, id: String, soundId: String) {
        if (isPlaying && currentId == id && player?.isPlaying == true) {
            return
        }
        stop()
        currentId = id
        val app = context.applicationContext
        acquireWakeLock(app)
        val resId = rawId(app, soundId) ?: rawId(app, "radar")
        audioManager = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        requestFocus()
        ensureAudible(audioManager)
        try {
            val next = MediaPlayer()
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .setLegacyStreamType(AudioManager.STREAM_MUSIC)
                .build()
            next.setAudioAttributes(attrs)
            if (Build.VERSION.SDK_INT < 26) {
                @Suppress("DEPRECATION")
                next.setAudioStreamType(AudioManager.STREAM_MUSIC)
            }
            if (resId != null) {
                next.setDataSource(
                    app,
                    Uri.parse("android.resource://${app.packageName}/$resId"),
                )
            } else {
                val name = soundId.lowercase().replace(Regex("[^a-z0-9_]"), "").ifEmpty { "radar" }
                val afd = try {
                    app.assets.openFd("flutter_assets/assets/sounds/$name.ogg")
                } catch (_: Exception) {
                    app.assets.openFd("flutter_assets/assets/sounds/radar.ogg")
                }
                next.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                afd.close()
            }
            next.isLooping = true
            next.setVolume(1f, 1f)
            next.setWakeMode(app, PowerManager.PARTIAL_WAKE_LOCK)
            next.prepare()
            next.start()
            player = next
            isPlaying = next.isPlaying
            if (!isPlaying) {
                next.start()
                isPlaying = next.isPlaying
            }
        } catch (_: Exception) {
            try {
                player?.release()
            } catch (_: Exception) {
            }
            player = if (resId != null) {
                MediaPlayer.create(app, resId)
            } else {
                null
            }?.apply {
                isLooping = true
                setVolume(1f, 1f)
                start()
            }
            isPlaying = player?.isPlaying == true
        }
    }

    @Synchronized
    fun stop() {
        try {
            player?.stop()
        } catch (_: Exception) {
        }
        try {
            player?.release()
        } catch (_: Exception) {
        }
        player = null
        isPlaying = false
        currentId = null
        restoreVolume()
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {
        }
        wakeLock = null
        audioManager = null
    }

    private fun requestFocus() {
        val am = audioManager ?: return
        @Suppress("DEPRECATION")
        am.requestAudioFocus(
            null,
            AudioManager.STREAM_MUSIC,
            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
        )
    }

    private fun ensureAudible(am: AudioManager?) {
        if (am == null) return
        try {
            val current = am.getStreamVolume(AudioManager.STREAM_MUSIC)
            if (current == 0) {
                restoredVolume = 0
                val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                am.setStreamVolume(
                    AudioManager.STREAM_MUSIC,
                    (max * 3 / 4).coerceAtLeast(1),
                    0,
                )
            }
        } catch (_: Exception) {
        }
    }

    private fun restoreVolume() {
        val am = audioManager
        val previous = restoredVolume
        restoredVolume = null
        if (am == null || previous == null) return
        try {
            am.setStreamVolume(AudioManager.STREAM_MUSIC, previous, 0)
        } catch (_: Exception) {
        }
    }

    private fun acquireWakeLock(context: Context) {
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "clock:ring").apply {
            setReferenceCounted(false)
            acquire(10 * 60 * 1000L)
        }
    }

    private fun rawId(context: Context, name: String): Int? {
        val cleaned = name.lowercase().replace(Regex("[^a-z0-9_]"), "")
        if (cleaned.isEmpty()) return null
        val id = context.resources.getIdentifier(cleaned, "raw", context.packageName)
        return if (id == 0) null else id
    }
}
