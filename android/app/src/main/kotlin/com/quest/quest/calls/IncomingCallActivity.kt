package com.quest.quest.calls

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.KeyEvent
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import com.quest.quest.MainActivity

/**
 * Dedicated lockscreen-capable incoming call activity (`showWhenLocked`, `turnScreenOn`).
 * Keeps MainActivity clean of permanent lockscreen exposure while giving Telegram/WhatsApp-grade
 * instant wake, native ringtone, and OS-precedent physical side-button silencing.
 */
class IncomingCallActivity : Activity() {

    companion object {
        private const val EXTRA_CALL_ID = "call_id"
        private const val EXTRA_CALLER_NAME = "caller_name"
        private const val EXTRA_IS_VIDEO = "is_video"

        fun launchIfLocked(
            context: Context,
            callId: String,
            callerName: String,
            isVideo: Boolean,
        ) {
            val km = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            if (km?.isKeyguardLocked != true) return
            val intent = Intent(context, IncomingCallActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(EXTRA_CALL_ID, callId)
                putExtra(EXTRA_CALLER_NAME, callerName)
                putExtra(EXTRA_IS_VIDEO, isVideo)
            }
            try {
                context.startActivity(intent)
            } catch (_: Exception) {
            }
        }
    }

    private lateinit var audioManager: QuestCallAudioManager
    private var callId: String = ""
    private var callerName: String = "Quest Call"
    private var isVideo: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableLockscreenWake()

        callId = intent?.getStringExtra(EXTRA_CALL_ID) ?: ""
        callerName = intent?.getStringExtra(EXTRA_CALLER_NAME) ?: "Quest Call"
        isVideo = intent?.getBooleanExtra(EXTRA_IS_VIDEO, false) ?: false

        audioManager = QuestCallAudioManager(applicationContext)
        audioManager.startRingtone()
        setContentView(buildNativeLockscreenLayout())
    }

    private fun enableLockscreenWake() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
            )
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        val handled = QuestSideButtonPolicy.handleKeyDown(
            context = this,
            mode = "ringing",
            keyCode = keyCode,
            audioManager = audioManager,
        ) { action ->
            when (action) {
                "answer" -> acceptCall()
                "decline" -> declineCall()
                "silence" -> {
                    audioManager.silenceRingtone()
                    CallNativeEventBridge.emitSideKey("silence")
                }
            }
        }
        return handled || super.onKeyDown(keyCode, event)
    }

    private fun acceptCall() {
        audioManager.silenceRingtone()
        CallNativeEventBridge.emitTelecomAction(callId, "answer")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            km?.requestDismissKeyguard(this, null)
        }
        val mainIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            data = Uri.parse("quest://call/$callId?action=accept")
            putExtra("call_route", "/call/$callId?action=accept")
        }
        startActivity(mainIntent)
        finish()
    }

    private fun declineCall() {
        audioManager.silenceRingtone()
        QuestConnectionService.markEnded(callId, "declined")
        CallNativeEventBridge.emitTelecomAction(callId, "decline")
        finish()
    }

    private fun buildNativeLockscreenLayout(): LinearLayout {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setBackgroundColor(Color.parseColor("#0B1120"))
            setPadding(64, 180, 64, 120)
        }

        val subtitle = TextView(this).apply {
            text = if (isVideo) "Incoming video call" else "Incoming voice call"
            textSize = 15f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
        }
        val title = TextView(this).apply {
            text = callerName
            textSize = 30f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 20, 0, 12)
        }
        val hint = TextView(this).apply {
            text = "Press Volume button to silence"
            textSize = 13f
            setTextColor(Color.parseColor("#64748B"))
            gravity = Gravity.CENTER
            setPadding(0, 8, 0, 120)
        }

        val spacer = LinearLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            )
        }

        val buttonRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }

        fun makeActionPill(label: String, hexColor: String, onClick: () -> Unit): TextView {
            return TextView(this).apply {
                text = label
                textSize = 16f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(Color.WHITE)
                gravity = Gravity.CENTER
                setPadding(56, 36, 56, 36)
                background = GradientDrawable().apply {
                    setColor(Color.parseColor(hexColor))
                    cornerRadius = 999f
                }
                setOnClickListener { onClick() }
            }
        }

        val declineBtn = makeActionPill("Decline", "#EF4444") { declineCall() }
        val silenceBtn = makeActionPill("Silence", "#334155") {
            audioManager.silenceRingtone()
            CallNativeEventBridge.emitSideKey("silence")
        }
        val answerBtn = makeActionPill("Answer", "#10B981") { acceptCall() }

        val lp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply {
            marginStart = 18
            marginEnd = 18
        }
        buttonRow.addView(declineBtn, lp)
        buttonRow.addView(silenceBtn, lp)
        buttonRow.addView(answerBtn, lp)

        root.addView(subtitle)
        root.addView(title)
        root.addView(hint)
        root.addView(spacer)
        root.addView(buttonRow)
        return root
    }

    override fun onDestroy() {
        audioManager.silenceRingtone()
        super.onDestroy()
    }
}
