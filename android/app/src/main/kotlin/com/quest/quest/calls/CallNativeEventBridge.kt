package com.quest.quest.calls

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Thread-safe event relay connecting Android Telecom/Audio/Lockscreen components
 * to Flutter's `com.quest.quest/call_side_keys` and `com.quest.quest/call_hardware_events` streams.
 */
object CallNativeEventBridge {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    var sideKeySink: EventChannel.EventSink? = null

    @Volatile
    var hardwareEventSink: EventChannel.EventSink? = null

    fun emitSideKey(action: String) {
        mainHandler.post {
            try {
                sideKeySink?.success(action)
            } catch (_: Exception) {
            }
        }
    }

    fun emitHardwareEvent(payload: Map<String, Any?>) {
        mainHandler.post {
            try {
                hardwareEventSink?.success(payload)
            } catch (_: Exception) {
            }
        }
    }

    fun emitTelecomAction(callId: String, action: String, isMuted: Boolean? = null) {
        val map = mutableMapOf<String, Any?>(
            "kind" to "telecom",
            "callId" to callId,
            "action" to action,
        )
        if (isMuted != null) {
            map["isMuted"] = isMuted
        }
        emitHardwareEvent(map)
    }

    fun emitAudioRoute(route: String) {
        emitHardwareEvent(mapOf("kind" to "audio_route", "route" to route))
    }

    fun emitAudioFocus(state: String) {
        emitHardwareEvent(mapOf("kind" to "audio_focus", "state" to state))
    }

    fun emitPipMode(isInPip: Boolean) {
        emitHardwareEvent(mapOf("kind" to "pip_mode", "isInPip" to isInPip))
    }
}
