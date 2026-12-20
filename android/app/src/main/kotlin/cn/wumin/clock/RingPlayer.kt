package cn.wumin.clock

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.PowerManager

/**
 * Single looping MediaPlayer for alarm/timer rings.
 * Created only when a ring starts — never at process launch.
 */
object RingPlayer {
    @Volatile
    var currentId: String? = null
        private set

    @Volatile
    var isPlaying: Boolean = false
        private set

    private var player: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null

    @Synchronized
    fun start(context: Context, id: String, soundId: String) {
        if (isPlaying && currentId == id) {
            return
        }
        stop()
        currentId = id
        val app = context.applicationContext
        acquireWakeLock(app)
        val resId = rawId(app, soundId) ?: rawId(app, "radar")
        if (resId == null) {
            isPlaying = true
            return
        }
        try {
            player = MediaPlayer.create(app, resId)?.apply {
                isLooping = true
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                start()
            }
            isPlaying = player != null
        } catch (_: Exception) {
            isPlaying = true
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
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {
        }
        wakeLock = null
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
