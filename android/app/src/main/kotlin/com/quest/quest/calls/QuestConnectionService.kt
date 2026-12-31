package com.quest.quest.calls

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.telecom.CallAudioState
import android.telecom.Connection
import android.telecom.ConnectionRequest
import android.telecom.ConnectionService
import android.telecom.DisconnectCause
import android.telecom.PhoneAccount
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import java.util.concurrent.ConcurrentHashMap

/**
 * Self-managed Android Telecom ConnectionService giving Quest native OS call arbitration,
 * GSM interruption handling, Bluetooth/car headset Answer/End support, and OS side-button delegation.
 */
class QuestConnectionService : ConnectionService() {

    companion object {
        private const val ACCOUNT_ID = "quest_self_managed_calls"
        const val EXTRA_CALL_ID = "quest_call_id"
        const val EXTRA_PEER_NAME = "quest_peer_name"
        const val EXTRA_IS_VIDEO = "quest_is_video"
        const val EXTRA_AVATAR_URL = "quest_avatar_url"

        private val activeConnections = ConcurrentHashMap<String, QuestCallConnection>()

        fun getPhoneAccountHandle(context: Context): PhoneAccountHandle {
            val component = ComponentName(context, QuestConnectionService::class.java)
            return PhoneAccountHandle(component, ACCOUNT_ID)
        }

        fun ensurePhoneAccountRegistered(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            try {
                val tm = context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
                    ?: return
                val handle = getPhoneAccountHandle(context)
                val account = PhoneAccount.builder(handle, "Quest Calls")
                    .setCapabilities(PhoneAccount.CAPABILITY_SELF_MANAGED)
                    .build()
                tm.registerPhoneAccount(account)
            } catch (_: Exception) {
            }
        }

        fun reportIncomingCall(
            context: Context,
            callId: String,
            callerName: String,
            isVideo: Boolean,
            avatarUrl: String?,
        ) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            ensurePhoneAccountRegistered(context)
            try {
                val tm = context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
                    ?: return
                val extras = Bundle().apply {
                    putString(EXTRA_CALL_ID, callId)
                    putString(EXTRA_PEER_NAME, callerName)
                    putBoolean(EXTRA_IS_VIDEO, isVideo)
                    if (!avatarUrl.isNullOrBlank()) {
                        putString(EXTRA_AVATAR_URL, avatarUrl)
                    }
                    putParcelable(
                        TelecomManager.EXTRA_INCOMING_CALL_ADDRESS,
                        Uri.fromParts("tel", callerName.filter { it.isLetterOrDigit() }.ifEmpty { "quest" }, null),
                    )
                }
                tm.addNewIncomingCall(getPhoneAccountHandle(context), extras)
            } catch (_: Exception) {
            }
        }

        fun reportOutgoingCall(
            context: Context,
            callId: String,
            peerName: String,
            isVideo: Boolean,
        ) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            ensurePhoneAccountRegistered(context)
            try {
                val tm = context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
                    ?: return
                val extras = Bundle().apply {
                    putString(EXTRA_CALL_ID, callId)
                    putString(EXTRA_PEER_NAME, peerName)
                    putBoolean(EXTRA_IS_VIDEO, isVideo)
                }
                val rootExtras = Bundle().apply {
                    putParcelable(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, getPhoneAccountHandle(context))
                    putBundle(TelecomManager.EXTRA_OUTGOING_CALL_EXTRAS, extras)
                }
                val uri = Uri.fromParts("tel", peerName.filter { it.isLetterOrDigit() }.ifEmpty { "quest" }, null)
                tm.placeCall(uri, rootExtras)
            } catch (_: Exception) {
            }
        }

        fun markConnected(callId: String) {
            activeConnections[callId]?.setActive()
        }

        fun markEnded(callId: String, reason: String) {
            val conn = activeConnections.remove(callId) ?: return
            val cause = when (reason) {
                "missed" -> DisconnectCause.MISSED
                "busy" -> DisconnectCause.BUSY
                "declined" -> DisconnectCause.REJECTED
                else -> DisconnectCause.LOCAL
            }
            conn.setDisconnected(DisconnectCause(cause))
            conn.destroy()
        }
    }

    override fun onCreateIncomingConnection(
        connectionManagerPhoneAccount: PhoneAccountHandle?,
        request: ConnectionRequest?,
    ): Connection {
        val extras = request?.extras ?: Bundle()
        val callId = extras.getString(EXTRA_CALL_ID) ?: ""
        val peerName = extras.getString(EXTRA_PEER_NAME) ?: "Quest Explorer"
        val isVideo = extras.getBoolean(EXTRA_IS_VIDEO, false)
        val conn = QuestCallConnection(this, callId, peerName, isVideo).apply {
            setRinging()
        }
        if (callId.isNotEmpty()) {
            activeConnections[callId] = conn
        }
        return conn
    }

    override fun onCreateOutgoingConnection(
        connectionManagerPhoneAccount: PhoneAccountHandle?,
        request: ConnectionRequest?,
    ): Connection {
        val extras = request?.extras ?: Bundle()
        val callId = extras.getString(EXTRA_CALL_ID) ?: ""
        val peerName = extras.getString(EXTRA_PEER_NAME) ?: "Quest Explorer"
        val isVideo = extras.getBoolean(EXTRA_IS_VIDEO, false)
        val conn = QuestCallConnection(this, callId, peerName, isVideo).apply {
            setDialing()
        }
        if (callId.isNotEmpty()) {
            activeConnections[callId] = conn
        }
        return conn
    }

    class QuestCallConnection(
        private val context: Context,
        private val callId: String,
        private val peerName: String,
        private val isVideo: Boolean,
    ) : Connection() {
        init {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                connectionProperties = PROPERTY_SELF_MANAGED
            }
            connectionCapabilities = CAPABILITY_HOLD or CAPABILITY_SUPPORT_HOLD or CAPABILITY_MUTE
            audioModeIsVoip = true
            setCallerDisplayName(peerName, TelecomManager.PRESENTATION_ALLOWED)
        }

        override fun onShowIncomingCallUi() {
            CallNativeEventBridge.emitTelecomAction(callId, "show_incoming_ui")
            IncomingCallActivity.launchIfLocked(context, callId, peerName, isVideo)
        }

        override fun onAnswer() {
            setActive()
            CallNativeEventBridge.emitTelecomAction(callId, "answer")
        }

        override fun onReject() {
            activeConnections.remove(callId)
            setDisconnected(DisconnectCause(DisconnectCause.REJECTED))
            destroy()
            CallNativeEventBridge.emitTelecomAction(callId, "decline")
        }

        override fun onSilence() {
            CallNativeEventBridge.emitTelecomAction(callId, "silence")
        }

        override fun onDisconnect() {
            activeConnections.remove(callId)
            setDisconnected(DisconnectCause(DisconnectCause.LOCAL))
            destroy()
            CallNativeEventBridge.emitTelecomAction(callId, "end")
        }

        override fun onHold() {
            setOnHold()
            CallNativeEventBridge.emitTelecomAction(callId, "hold")
        }

        override fun onUnhold() {
            setActive()
            CallNativeEventBridge.emitTelecomAction(callId, "unhold")
        }

        override fun onCallAudioStateChanged(state: CallAudioState?) {
            if (state == null) return
            val route = when (state.route) {
                CallAudioState.ROUTE_SPEAKER -> "speaker"
                CallAudioState.ROUTE_BLUETOOTH -> "bluetooth"
                CallAudioState.ROUTE_WIRED_HEADSET -> "wired_headset"
                else -> "earpiece"
            }
            CallNativeEventBridge.emitAudioRoute(route)
            CallNativeEventBridge.emitTelecomAction(callId, "toggle_mute", isMuted = state.isMuted)
        }
    }
}
