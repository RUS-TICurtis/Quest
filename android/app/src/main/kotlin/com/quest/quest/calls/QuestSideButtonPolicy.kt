package com.quest.quest.calls

import android.content.Context
import android.provider.Settings
import android.view.KeyEvent

/**
 * Resolves hardware side-button behavior during ringing and active calls while
 * giving strict precedence to Android OS / Accessibility / OEM call button settings:
 *
 * - Inspects `Settings.Secure.INCALL_POWER_BUTTON_BEHAVIOR` (Power ends call)
 *   and known OEM volume-key-to-answer flags before falling back to defaults.
 * - Ringing default (Telegram/WhatsApp & OS dialer parity):
 *   Volume Up/Down silence ringtone & vibration without declining;
 *   Headset Hook / Call key answers; End Call key declines.
 * - Active call default:
 *   Volume Up/Down ALWAYS pass through (`false`) so Android adjusts call volume
 *   natively (never hijacking volume-down as mute); Headset Hook toggles mute;
 *   End Call ends the call.
 */
object QuestSideButtonPolicy {

    /** Returns true if Android Accessibility "Power button ends call" is enabled. */
    fun isPowerButtonEndsCallEnabled(context: Context): Boolean {
        return try {
            // Settings.Secure.INCALL_POWER_BUTTON_BEHAVIOR: 1 = screen off, 2 = hangup
            Settings.Secure.getInt(
                context.contentResolver,
                "incall_power_button_behavior",
                1,
            ) == 2
        } catch (_: Exception) {
            false
        }
    }

    /**
     * Checks known OEM/Accessibility settings where the user explicitly configured
     * Volume Up to answer incoming calls (e.g., Samsung `answering_call_mode` or
     * Accessibility `volume_key_answer`). Defaults to false to prevent pocket answers.
     */
    fun isVolumeUpToAnswerEnabled(context: Context): Boolean {
        val resolver = context.contentResolver
        val systemKeys = arrayOf("answering_call_mode", "volume_key_answer", "call_answer_volume_up")
        for (key in systemKeys) {
            try {
                if (Settings.System.getInt(resolver, key, 0) == 1) {
                    return true
                }
            } catch (_: Exception) {
            }
            try {
                if (Settings.Secure.getInt(resolver, key, 0) == 1) {
                    return true
                }
            } catch (_: Exception) {
            }
        }
        return false
    }

    /**
     * Handles physical key presses for [mode] (`"none"` | `"ringing"` | `"active"`).
     * Returns `true` if the key event was consumed, `false` to let Android OS handle it.
     */
    fun handleKeyDown(
        context: Context,
        mode: String,
        keyCode: Int,
        audioManager: QuestCallAudioManager,
        onAction: (String) -> Unit,
    ): Boolean {
        if (mode == "ringing") {
            when (keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP -> {
                    if (isVolumeUpToAnswerEnabled(context)) {
                        audioManager.silenceRingtone()
                        onAction("answer")
                    } else {
                        audioManager.silenceRingtone()
                        onAction("silence")
                    }
                    return true
                }
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    audioManager.silenceRingtone()
                    onAction("silence")
                    return true
                }
                KeyEvent.KEYCODE_HEADSETHOOK,
                KeyEvent.KEYCODE_CALL -> {
                    audioManager.silenceRingtone()
                    onAction("answer")
                    return true
                }
                KeyEvent.KEYCODE_ENDCALL -> {
                    audioManager.silenceRingtone()
                    onAction("decline")
                    return true
                }
            }
        } else if (mode == "active") {
            when (keyCode) {
                // Never intercept VOLUME_UP or VOLUME_DOWN during active calls — let
                // Android adjust STREAM_VOICE_CALL volume natively.
                KeyEvent.KEYCODE_VOLUME_UP,
                KeyEvent.KEYCODE_VOLUME_DOWN -> return false

                KeyEvent.KEYCODE_HEADSETHOOK -> {
                    onAction("toggle_mute")
                    return true
                }
                KeyEvent.KEYCODE_ENDCALL -> {
                    onAction("end")
                    return true
                }
            }
        }
        return false
    }
}
