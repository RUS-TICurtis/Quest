package com.quest.quest

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.IBinder
import com.quest.quest.calls.CallNativeEventBridge

class QuestCallForegroundService : Service() {
    companion object {
        const val ACTION_START = "com.quest.quest.action.START_CALL_FGS"
        const val ACTION_MUTE = "com.quest.quest.action.CALL_FGS_MUTE"
        const val ACTION_END = "com.quest.quest.action.CALL_FGS_END"
        const val EXTRA_CALL_ID = "call_id"
        const val EXTRA_PEER_NAME = "peer_name"
        const val EXTRA_IS_VIDEO = "is_video"
        const val EXTRA_IS_MUTED = "is_muted"
        private const val CHANNEL_ID = "quest_calls"
        private const val NOTIFICATION_ID = 5001

        fun start(
            context: Context,
            callId: String,
            peerName: String,
            isVideo: Boolean,
            isMuted: Boolean = false,
        ) {
            val intent = Intent(context, QuestCallForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_CALL_ID, callId)
                putExtra(EXTRA_PEER_NAME, peerName)
                putExtra(EXTRA_IS_VIDEO, isVideo)
                putExtra(EXTRA_IS_MUTED, isMuted)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        /** Uses stopService directly so background stops never throw Android 8+ IllegalStateException. */
        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, QuestCallForegroundService::class.java))
            } catch (_: Exception) {
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val callId = intent?.getStringExtra(EXTRA_CALL_ID) ?: ""
        when (intent?.action) {
            ACTION_MUTE -> {
                CallNativeEventBridge.emitTelecomAction(callId, "toggle_mute")
                return START_NOT_STICKY
            }
            ACTION_END -> {
                CallNativeEventBridge.emitTelecomAction(callId, "end")
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
        }

        val peerName = intent?.getStringExtra(EXTRA_PEER_NAME) ?: "Quest Call"
        val isVideo = intent?.getBooleanExtra(EXTRA_IS_VIDEO, false) ?: false
        val isMuted = intent?.getBooleanExtra(EXTRA_IS_MUTED, false) ?: false

        ensureChannel()
        val notification = buildNotification(callId, peerName, isVideo, isMuted)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            var serviceTypes = ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL or
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            if (isVideo) {
                serviceTypes = serviceTypes or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
            }
            try {
                startForeground(NOTIFICATION_ID, notification, serviceTypes)
            } catch (_: SecurityException) {
                // Graceful fallback if phoneCall FGS permission was revoked
                var fallbackTypes = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                if (isVideo) {
                    fallbackTypes = fallbackTypes or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
                }
                startForeground(NOTIFICATION_ID, notification, fallbackTypes)
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            var serviceTypes = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            if (isVideo) {
                serviceTypes = serviceTypes or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
            }
            startForeground(NOTIFICATION_ID, notification, serviceTypes)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        return START_NOT_STICKY
    }

    override fun onDestroy() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Calls",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Incoming and ongoing voice and video calls"
                }
                nm.createNotificationChannel(channel)
            }
        }
    }

    private fun buildNotification(
        callId: String,
        peerName: String,
        isVideo: Boolean,
        isMuted: Boolean,
    ): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            if (callId.isNotEmpty()) {
                data = Uri.parse("quest://call/$callId")
                putExtra("call_route", "/call/$callId")
            }
        }
        val contentPendingIntent = PendingIntent.getActivity(
            this,
            10,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val endIntent = Intent(this, QuestCallForegroundService::class.java).apply {
            action = ACTION_END
            putExtra(EXTRA_CALL_ID, callId)
        }
        val endPendingIntent = PendingIntent.getService(
            this,
            11,
            endIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val muteIntent = Intent(this, QuestCallForegroundService::class.java).apply {
            action = ACTION_MUTE
            putExtra(EXTRA_CALL_ID, callId)
        }
        val mutePendingIntent = PendingIntent.getService(
            this,
            12,
            muteIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        builder
            .setContentTitle(peerName)
            .setContentText(if (isVideo) "Ongoing video call" else "Ongoing voice call")
            .setSmallIcon(R.drawable.ic_stat_quest)
            .setOngoing(true)
            .setUsesChronometer(true)
            .setCategory(Notification.CATEGORY_CALL)
            .setContentIntent(contentPendingIntent)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val caller = Person.Builder().setName(peerName).setImportant(true).build()
            builder.setStyle(Notification.CallStyle.forOngoingCall(caller, endPendingIntent))
            builder.addAction(
                Notification.Action.Builder(
                    null,
                    if (isMuted) "Unmute" else "Mute",
                    mutePendingIntent,
                ).build(),
            )
        } else {
            @Suppress("DEPRECATION")
            builder.addAction(0, if (isMuted) "Unmute" else "Mute", mutePendingIntent)
            @Suppress("DEPRECATION")
            builder.addAction(0, "Hang Up", endPendingIntent)
        }

        return builder.build()
    }
}
