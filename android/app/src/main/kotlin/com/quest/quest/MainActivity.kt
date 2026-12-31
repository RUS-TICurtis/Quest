package com.quest.quest

import android.app.PictureInPictureParams
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.util.Rational
import android.view.KeyEvent
import android.view.WindowManager
import com.quest.quest.calls.CallNativeEventBridge
import com.quest.quest.calls.QuestCallAudioManager
import com.quest.quest.calls.QuestConnectionService
import com.quest.quest.calls.QuestSideButtonPolicy
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val STORAGE_CHANNEL = "com.quest.quest/storage"
        private const val CALL_HARDWARE_CHANNEL = "com.quest.quest/call_hardware"
        private const val CALL_SIDE_KEYS_CHANNEL = "com.quest.quest/call_side_keys"
        private const val CALL_HARDWARE_EVENTS_CHANNEL = "com.quest.quest/call_hardware_events"
    }

    private var proximityWakeLock: PowerManager.WakeLock? = null
    private var sideKeyMode: String = "none" // "none" | "ringing" | "active"
    private var autoPipEnabled: Boolean = false
    private var pendingCallRoute: String? = null
    private lateinit var callAudioManager: QuestCallAudioManager
    private lateinit var shareBridge: ShareBridgeHandler

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        callAudioManager = QuestCallAudioManager(applicationContext)
        QuestConnectionService.ensurePhoneAccountRegistered(applicationContext)
        captureCallRouteIntent(intent)
        shareBridge = ShareBridgeHandler(this)
        shareBridge.handleInitialIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureCallRouteIntent(intent)
        if (::shareBridge.isInitialized) {
            shareBridge.handleNewIntent(intent)
        }
    }

    private fun captureCallRouteIntent(intent: Intent?) {
        val route = intent?.getStringExtra("call_route")?.takeIf { it.startsWith("/call/") }
            ?: return
        pendingCallRoute = route
        CallNativeEventBridge.emitHardwareEvent(
            mapOf("kind" to "launch_route", "route" to route),
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!::callAudioManager.isInitialized) {
            callAudioManager = QuestCallAudioManager(applicationContext)
        }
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
                    callAudioManager.setCallAudioMode(inCall)
                    result.success(true)
                }
                "setSideKeyInterceptMode" -> {
                    sideKeyMode = call.argument<String>("mode") ?: "none"
                    result.success(true)
                }
                "reportIncomingCall" -> {
                    val callId = call.argument<String>("callId") ?: ""
                    val callerName = call.argument<String>("callerName") ?: "Quest Call"
                    val isVideo = call.argument<Boolean>("isVideo") ?: false
                    val avatarUrl = call.argument<String>("callerAvatarUrl")
                    QuestConnectionService.reportIncomingCall(
                        applicationContext,
                        callId,
                        callerName,
                        isVideo,
                        avatarUrl,
                    )
                    result.success(true)
                }
                "reportOutgoingCall" -> {
                    val callId = call.argument<String>("callId") ?: ""
                    val peerName = call.argument<String>("peerName") ?: "Quest Call"
                    val isVideo = call.argument<Boolean>("isVideo") ?: false
                    QuestConnectionService.reportOutgoingCall(
                        applicationContext,
                        callId,
                        peerName,
                        isVideo,
                    )
                    result.success(true)
                }
                "reportCallConnected" -> {
                    val callId = call.argument<String>("callId") ?: ""
                    QuestConnectionService.markConnected(callId)
                    result.success(true)
                }
                "reportCallEnded" -> {
                    val callId = call.argument<String>("callId") ?: ""
                    val reason = call.argument<String>("reason") ?: "hangup"
                    QuestConnectionService.markEnded(callId, reason)
                    result.success(true)
                }
                "startRingtone" -> {
                    callAudioManager.startRingtone()
                    result.success(true)
                }
                "silenceRingtone" -> {
                    callAudioManager.silenceRingtone()
                    result.success(true)
                }
                "playTone" -> {
                    val tone = call.argument<String>("tone") ?: ""
                    callAudioManager.playTone(tone)
                    result.success(true)
                }
                "stopTones" -> {
                    callAudioManager.stopTones()
                    result.success(true)
                }
                "getAvailableAudioRoutes" -> {
                    result.success(callAudioManager.getAvailableAudioRoutes())
                }
                "setAudioRoute" -> {
                    val route = call.argument<String>("route") ?: "earpiece"
                    callAudioManager.setAudioRoute(route)
                    result.success(true)
                }
                "enterAndroidPip" -> {
                    val aspectW = call.argument<Int>("aspectWidth") ?: 9
                    val aspectH = call.argument<Int>("aspectHeight") ?: 16
                    result.success(enterVideoPip(aspectW, aspectH))
                }
                "setAutoPipEnabled" -> {
                    autoPipEnabled = call.argument<Boolean>("enabled") ?: false
                    updateAutoPipParams(autoPipEnabled)
                    result.success(true)
                }
                "startCallForegroundService" -> {
                    val callId = call.argument<String>("callId") ?: ""
                    val peerName = call.argument<String>("peerName") ?: "Quest Call"
                    val isVideo = call.argument<Boolean>("isVideo") ?: false
                    val isMuted = call.argument<Boolean>("isMuted") ?: false
                    try {
                        QuestCallForegroundService.start(
                            applicationContext,
                            callId,
                            peerName,
                            isVideo,
                            isMuted,
                        )
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "stopCallForegroundService" -> {
                    QuestCallForegroundService.stop(applicationContext)
                    result.success(true)
                }
                "consumePendingCallRoute" -> {
                    val route = pendingCallRoute
                    pendingCallRoute = null
                    result.success(route)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CALL_SIDE_KEYS_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                CallNativeEventBridge.sideKeySink = events
            }

            override fun onCancel(arguments: Any?) {
                CallNativeEventBridge.sideKeySink = null
            }
        })

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CALL_HARDWARE_EVENTS_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                CallNativeEventBridge.hardwareEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                CallNativeEventBridge.hardwareEventSink = null
            }
        })
    }

    private fun enterVideoPip(aspectW: Int, aspectH: Int): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(aspectW.coerceAtLeast(1), aspectH.coerceAtLeast(1)))
                .build()
            enterPictureInPictureMode(params)
        } catch (_: Exception) {
            false
        }
    }

    private fun updateAutoPipParams(enabled: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        runOnUiThread {
            try {
                val params = PictureInPictureParams.Builder()
                    .setAspectRatio(Rational(9, 16))
                    .setAutoEnterEnabled(enabled)
                    .build()
                setPictureInPictureParams(params)
            } catch (_: Exception) {
            }
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (autoPipEnabled && Build.VERSION.SDK_INT in Build.VERSION_CODES.O until Build.VERSION_CODES.S) {
            enterVideoPip(9, 16)
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        CallNativeEventBridge.emitPipMode(isInPictureInPictureMode)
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
                proximityWakeLock?.acquire(60 * 60 * 1000L)
            }
        } else {
            if (proximityWakeLock?.isHeld == true) {
                proximityWakeLock?.release()
            }
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (::callAudioManager.isInitialized) {
            val handled = QuestSideButtonPolicy.handleKeyDown(
                context = this,
                mode = sideKeyMode,
                keyCode = keyCode,
                audioManager = callAudioManager,
            ) { action ->
                CallNativeEventBridge.emitSideKey(action)
            }
            if (handled) return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onDestroy() {
        setProximityScreenOff(false)
        if (::callAudioManager.isInitialized) {
            callAudioManager.dispose()
        }
        sideKeyMode = "none"
        autoPipEnabled = false
        CallNativeEventBridge.sideKeySink = null
        CallNativeEventBridge.hardwareEventSink = null
        if (::shareBridge.isInitialized) {
            shareBridge.dispose()
        }
        super.onDestroy()
    }
}
