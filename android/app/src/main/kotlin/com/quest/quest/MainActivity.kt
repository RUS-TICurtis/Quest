package com.quest.quest

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val STORAGE_CHANNEL = "com.quest.quest/storage"
        private const val CALL_HARDWARE_CHANNEL = "com.quest.quest/call_hardware"
        private const val CALL_SIDE_KEYS_CHANNEL = "com.quest.quest/call_side_keys"
    }

    private var proximityWakeLock: PowerManager.WakeLock? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var sideKeyMode: String = "none" // "none" | "ringing" | "active"
    private var sideKeySink: EventChannel.EventSink? = null
    private lateinit var shareBridge: ShareBridgeHandler

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        shareBridge = ShareBridgeHandler(this)
        shareBridge.handleInitialIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (::shareBridge.isInitialized) {
            shareBridge.handleNewIntent(intent)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!::shareBridge.isInitialized) {
            shareBridge = ShareBridgeHandler(this)
        }
        shareBridge.attachToEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            STORAGE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getExternalMediaDir" -> {
                    @Suppress("DEPRECATION")
                    val mediaDirs = applicationContext.externalMediaDirs
                    val primaryDir = mediaDirs?.firstOrNull { it != null }
                    if (primaryDir != null) {
                        if (!primaryDir.exists()) {
                            primaryDir.mkdirs()
                        }
                        result.success(primaryDir.absolutePath)
                    } else {
                        result.success(null)
                    }
                }
                "scanMediaFile" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        MediaScannerConnection.scanFile(
                            applicationContext,
                            arrayOf(path),
                            null,
                            null,
                        )
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CALL_HARDWARE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setProximityEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    setProximityScreenOff(enabled)
                    result.success(true)
                }
                "setKeepScreenOn" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                "setCallAudioMode" -> {
                    val inCall = call.argument<Boolean>("inCall") ?: false
                    val audioManager =
                        getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    if (audioManager != null) {
                        if (inCall) {
                            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val req = AudioFocusRequest.Builder(
                                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE,
                                ).setAudioAttributes(
                                    AudioAttributes.Builder()
                                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                                        .build(),
                                ).build()
                                audioFocusRequest = req
                                audioManager.requestAudioFocus(req)
                            }
                        } else {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                audioFocusRequest?.let {
                                    audioManager.abandonAudioFocusRequest(it)
                                }
                                audioFocusRequest = null
                            }
                            audioManager.mode = AudioManager.MODE_NORMAL
                        }
                    }
                    result.success(true)
                }
                "setSideKeyInterceptMode" -> {
                    sideKeyMode = call.argument<String>("mode") ?: "none"
                    result.success(true)
                }
                "startCallForegroundService" -> {
                    val peerName = call.argument<String>("peerName") ?: "Quest Call"
                    val isVideo = call.argument<Boolean>("isVideo") ?: false
                    try {
                        QuestCallForegroundService.start(applicationContext, peerName, isVideo)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "stopCallForegroundService" -> {
                    try {
                        QuestCallForegroundService.stop(applicationContext)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CALL_SIDE_KEYS_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                sideKeySink = events
            }

            override fun onCancel(arguments: Any?) {
                sideKeySink = null
            }
        })
    }

    private fun setProximityScreenOff(enabled: Boolean) {
        val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
        if (enabled) {
            if (proximityWakeLock == null &&
                powerManager.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)
            ) {
                proximityWakeLock = powerManager.newWakeLock(
                    PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK,
                    "quest:call_proximity",
                )
            }
            if (proximityWakeLock?.isHeld == false) {
                proximityWakeLock?.acquire(60 * 60 * 1000L) // 1h safety timeout
            }
        } else {
            if (proximityWakeLock?.isHeld == true) {
                proximityWakeLock?.release()
            }
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (sideKeyMode == "ringing") {
            when (keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP,
                KeyEvent.KEYCODE_HEADSETHOOK,
                KeyEvent.KEYCODE_CALL -> {
                    sideKeySink?.success("answer")
                    return true
                }
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    sideKeySink?.success("silence")
                    return true
                }
                KeyEvent.KEYCODE_ENDCALL -> {
                    sideKeySink?.success("decline")
                    return true
                }
            }
        } else if (sideKeyMode == "active") {
            when (keyCode) {
                KeyEvent.KEYCODE_HEADSETHOOK,
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    sideKeySink?.success("toggle_mute")
                    return true
                }
                KeyEvent.KEYCODE_ENDCALL -> {
                    sideKeySink?.success("end")
                    return true
                }
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onDestroy() {
        setProximityScreenOff(false)
        val audioManager =
            getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        if (audioManager != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let {
                    audioManager.abandonAudioFocusRequest(it)
                }
                audioFocusRequest = null
            }
            audioManager.mode = AudioManager.MODE_NORMAL
        }
        sideKeyMode = "none"
        sideKeySink = null
        if (::shareBridge.isInitialized) {
            shareBridge.dispose()
        }
        super.onDestroy()
    }
}
