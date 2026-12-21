package cn.wumin.clock

/** Messenger contract. No sherpa types — safe to load in the UI process. */
object WakeIpc {
    const val SERVICE = "cn.wumin.clock.WakeService"
    const val MSG_START_WAKE = 1
    const val MSG_START_CONVERSE = 2
    const val MSG_STOP = 3
    const val MSG_ON_WAKE = 10
    const val MSG_ON_SPEECH = 11
    const val MSG_ON_STATUS = 12
    const val MSG_ON_RECORDING = 13
    const val MSG_AUDIO = 14
    const val KEY_ENCODED = "encoded"
    const val KEY_PCM = "pcm"
    const val KEY_TEXT = "text"
    const val KEY_FINAL = "final"
    const val KEY_STATUS = "status"
}
