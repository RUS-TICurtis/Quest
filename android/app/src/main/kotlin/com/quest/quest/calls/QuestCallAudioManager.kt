package com.quest.quest.calls

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Native Android call audio engine:
 * - Plays device's default RingtoneManager ringtone + vibration respecting Silent/Vibrate/DND.
 * - Generates subtle native ToneGenerator cues (ringback, busy, reconnecting, call-ended).
 * - Manages MODE_IN_COMMUNICATION + AudioFocus with OnAudioFocusChangeListener for GSM arbitration.
 * - Enumerates and switches audio routes (Earpiece, Speaker, Bluetooth, Wired Headset).
 */
class QuestCallAudioManager(private val appContext: Context) {
    private val audioManager =
        appContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
    private val mainHandler = Handler(Looper.getMainLooper())

    private var activeRingtone: Ringtone? = null
    private var toneGenerator: ToneGenerator? = null
    private var toneLoopRunnable: Runnable? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var commDeviceListener: AudioManager.OnCommunicationDeviceChangedListener? = null

    private val focusChangeListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
        when (focusChange) {
            AudioManager.AUDIOFOCUS_GAIN -> CallNativeEventBridge.emitAudioFocus("gained")
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK ->
                CallNativeEventBridge.emitAudioFocus("lost_transient")
            AudioManager.AUDIOFOCUS_LOSS ->
                CallNativeEventBridge.emitAudioFocus("lost_permanent")
        }
    }

    fun startRingtone() {
        silenceRingtone()
        val am = audioManager ?: return
        val ringerMode = am.ringerMode
        if (ringerMode == AudioManager.RINGER_MODE_SILENT) {
            return
        }

        if (ringerMode == AudioManager.RINGER_MODE_NORMAL) {
            try {
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                val ringtone = RingtoneManager.getRingtone(appContext, uri)
                if (ringtone != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                        ringtone.audioAttributes = AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        ringtone.isLooping = true
                    }
                    ringtone.play()
                    activeRingtone = ringtone
                }
            } catch (_: Exception) {
            }
        }

        startVibrationPattern()
    }

    fun silenceRingtone() {
        try {
            activeRingtone?.stop()
        } catch (_: Exception) {
        }
        activeRingtone = null
        stopVibration()
    }

    private fun startVibrationPattern() {
        try {
            val vibrator = resolveVibrator() ?: return
            if (!vibrator.hasVibrator()) return
            val pattern = longArrayOf(0, 600, 900)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(pattern, 0)
            }
        } catch (_: Exception) {
        }
    }

    private fun stopVibration() {
        try {
            resolveVibrator()?.cancel()
        } catch (_: Exception) {
        }
    }

    private fun resolveVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = appContext.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            appContext.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    fun playTone(tone: String) {
        stopTones()
        try {
            val gen = ToneGenerator(AudioManager.STREAM_VOICE_CALL, 55)
            toneGenerator = gen
            when (tone) {
                "ringback" -> {
                    val loop = object : Runnable {
                        override fun run() {
                            try {
                                toneGenerator?.startTone(ToneGenerator.TONE_SUP_RINGTONE, 1400)
                                mainHandler.postDelayed(this, 3600)
                            } catch (_: Exception) {
                            }
                        }
                    }
                    toneLoopRunnable = loop
                    mainHandler.post(loop)
                }
                "busy" -> {
                    gen.startTone(ToneGenerator.TONE_SUP_BUSY, 1200)
                    mainHandler.postDelayed({ stopTones() }, 1350)
                }
                "reconnecting" -> {
                    gen.startTone(ToneGenerator.TONE_PROP_BEEP, 220)
                    mainHandler.postDelayed({ stopTones() }, 300)
                }
                "ended" -> {
                    gen.startTone(ToneGenerator.TONE_PROP_PROMPT, 260)
                    mainHandler.postDelayed({ stopTones() }, 340)
                }
            }
        } catch (_: Exception) {
        }
    }

    fun stopTones() {
        toneLoopRunnable?.let { mainHandler.removeCallbacks(it) }
        toneLoopRunnable = null
        try {
            toneGenerator?.stopTone()
            toneGenerator?.release()
        } catch (_: Exception) {
        }
        toneGenerator = null
    }

    fun setCallAudioMode(inCall: Boolean) {
        val am = audioManager ?: return
        if (inCall) {
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val req = AudioFocusRequest.Builder(
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE,
                ).setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                ).setOnAudioFocusChangeListener(focusChangeListener).build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            }
            registerRouteListener(am)
        } else {
            unregisterRouteListener(am)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                try {
                    am.clearCommunicationDevice()
                } catch (_: Exception) {
                }
            } else {
                @Suppress("DEPRECATION")
                am.isSpeakerphoneOn = false
            }
            am.mode = AudioManager.MODE_NORMAL
        }
    }

    fun getAvailableAudioRoutes(): List<Map<String, String>> {
        val am = audioManager ?: return defaultRoutes()
        val results = linkedMapOf<String, String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val devices = try {
                am.availableCommunicationDevices
            } catch (_: Exception) {
                emptyList()
            }
            for (device in devices) {
                when (device.type) {
                    AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                    AudioDeviceInfo.TYPE_BLE_HEADSET,
                    AudioDeviceInfo.TYPE_HEARING_AID -> {
                        val name = device.productName?.toString()?.takeIf { it.isNotBlank() }
                            ?: "Bluetooth"
                        results["bluetooth"] = name
                    }
                    AudioDeviceInfo.TYPE_WIRED_HEADSET,
                    AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                    AudioDeviceInfo.TYPE_USB_HEADSET -> {
                        results["wired_headset"] = "Wired Headset"
                    }
                    AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> {
                        results["earpiece"] = "Phone"
                    }
                    AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> {
                        results["speaker"] = "Speaker"
                    }
                }
            }
        }
        if (results.isEmpty()) {
            return defaultRoutes()
        }
        return results.map { (route, label) -> mapOf("route" to route, "label" to label) }
    }

    fun setAudioRoute(route: String) {
        val am = audioManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val targetTypes = when (route) {
                "speaker" -> setOf(AudioDeviceInfo.TYPE_BUILTIN_SPEAKER)
                "bluetooth" -> setOf(
                    AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                    AudioDeviceInfo.TYPE_BLE_HEADSET,
                    AudioDeviceInfo.TYPE_HEARING_AID,
                )
                "wired_headset", "wiredHeadset" -> setOf(
                    AudioDeviceInfo.TYPE_WIRED_HEADSET,
                    AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                    AudioDeviceInfo.TYPE_USB_HEADSET,
                )
                else -> setOf(AudioDeviceInfo.TYPE_BUILTIN_EARPIECE)
            }
            val match = try {
                am.availableCommunicationDevices.firstOrNull { it.type in targetTypes }
            } catch (_: Exception) {
                null
            }
            if (match != null) {
                try {
                    am.setCommunicationDevice(match)
                    return
                } catch (_: Exception) {
                }
            }
        }
        @Suppress("DEPRECATION")
        when (route) {
            "speaker" -> {
                am.stopBluetoothSco()
                am.isBluetoothScoOn = false
                am.isSpeakerphoneOn = true
            }
            "bluetooth" -> {
                am.isSpeakerphoneOn = false
                am.startBluetoothSco()
                am.isBluetoothScoOn = true
            }
            else -> {
                am.stopBluetoothSco()
                am.isBluetoothScoOn = false
                am.isSpeakerphoneOn = false
            }
        }
    }

    private fun registerRouteListener(am: AudioManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || commDeviceListener != null) return
        val listener = AudioManager.OnCommunicationDeviceChangedListener { device ->
            val route = when (device?.type) {
                AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "speaker"
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                AudioDeviceInfo.TYPE_BLE_HEADSET,
                AudioDeviceInfo.TYPE_HEARING_AID -> "bluetooth"
                AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                AudioDeviceInfo.TYPE_USB_HEADSET -> "wired_headset"
                else -> "earpiece"
            }
            CallNativeEventBridge.emitAudioRoute(route)
        }
        commDeviceListener = listener
        try {
            am.addOnCommunicationDeviceChangedListener(appContext.mainExecutor, listener)
        } catch (_: Exception) {
        }
    }

    private fun unregisterRouteListener(am: AudioManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        commDeviceListener?.let {
            try {
                am.removeOnCommunicationDeviceChangedListener(it)
            } catch (_: Exception) {
            }
        }
        commDeviceListener = null
    }

    private fun defaultRoutes(): List<Map<String, String>> = listOf(
        mapOf("route" to "earpiece", "label" to "Phone"),
        mapOf("route" to "speaker", "label" to "Speaker"),
    )

    fun dispose() {
        silenceRingtone()
        stopTones()
        setCallAudioMode(false)
    }
}
