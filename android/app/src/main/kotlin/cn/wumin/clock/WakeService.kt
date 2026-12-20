package cn.wumin.clock

import android.app.Service
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger

/**
 * Isolated `:wake` process. [SherpaVoice] JNI loads here after the clock UI
 * is already up. A native crash kills this process only.
 */
class WakeService : Service() {
    private var client: Messenger? = null

    private val incoming = object : Handler(Looper.getMainLooper()) {
        override fun handleMessage(msg: Message) {
            if (msg.replyTo != null) client = msg.replyTo
            when (msg.what) {
                WakeIpc.MSG_START_WAKE -> {
                    startWake(msg.data.getString(WakeIpc.KEY_ENCODED).orEmpty())
                }
                WakeIpc.MSG_START_CONVERSE -> startConverse()
                WakeIpc.MSG_STOP -> {
                    try {
                        SherpaVoice.stop()
                    } catch (_: Throwable) {
                    }
                }
                WakeIpc.MSG_AUDIO -> {
                    val pcm = msg.data.getShortArray(WakeIpc.KEY_PCM) ?: return
                    try {
                        SherpaVoice.pushPcm(pcm)
                    } catch (_: Throwable) {
                    }
                }
                else -> super.handleMessage(msg)
            }
        }
    }

    private val messenger = Messenger(incoming)

    override fun onBind(intent: Intent?): IBinder {
        return messenger.binder
    }

    override fun onUnbind(intent: Intent?): Boolean {
        try {
            SherpaVoice.stop()
        } catch (_: Throwable) {
        }
        client = null
        return false
    }

    override fun onDestroy() {
        try {
            SherpaVoice.release()
        } catch (_: Throwable) {
        }
        super.onDestroy()
    }

    private fun startWake(encoded: String) {
        val ok = try {
            SherpaVoice.startWake(
                this,
                encoded,
                onWake = { send(WakeIpc.MSG_ON_WAKE, Bundle()) },
                onStatus = { status -> sendStatus(status) },
            )
        } catch (_: Throwable) {
            false
        }
        if (!ok) {
            sendStatus("本机唤醒未能启动，时钟仍可用")
        }
    }

    private fun startConverse() {
        val ok = try {
            SherpaVoice.startConversation(
                this,
                onSpeech = { text, isFinal ->
                    send(
                        WakeIpc.MSG_ON_SPEECH,
                        Bundle().apply {
                            putString(WakeIpc.KEY_TEXT, text)
                            putBoolean(WakeIpc.KEY_FINAL, isFinal)
                        },
                    )
                },
                onStatus = { status -> sendStatus(status) },
            )
        } catch (_: Throwable) {
            false
        }
        if (!ok) {
            sendStatus("本机听写未能启动，时钟仍可用")
        }
    }

    private fun sendStatus(status: String) {
        send(WakeIpc.MSG_ON_STATUS, Bundle().apply { putString(WakeIpc.KEY_STATUS, status) })
    }

    private fun send(what: Int, data: Bundle) {
        val target = client ?: return
        try {
            val msg = Message.obtain(null, what)
            msg.data = data
            target.send(msg)
        } catch (_: Exception) {
        }
    }
}
