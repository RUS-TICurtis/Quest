package com.quest.quest

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Native bi-directional Android Share Sheet bridge for Quest.
 *
 * Handles:
 * - Inbound cold-start and warm-start ACTION_SEND / ACTION_SEND_MULTIPLE intents
 *   across .ShareToChatAlias, .ShareToStoryAlias, and .ShareToPostAlias.
 * - Background-threaded content:// copying into cacheDir/shared_inbound/
 *   with strict 50 MB per-file and 10-file limits.
 * - Outbound native share sheet via FileProvider + ClipData rich preview.
 * - Direct Share dynamic shortcuts via ShortcutManagerCompat.
 */
class ShareBridgeHandler(private val activity: Activity) {
    companion object {
        private const val METHODS_CHANNEL = "com.quest.quest/share_methods"
        private const val EVENTS_CHANNEL = "com.quest.quest/share_inbound_stream"
        private const val SHARE_TARGET_CATEGORY = "com.quest.quest.category.SHARE_TARGET"
        private const val INBOUND_CACHE_DIR = "shared_inbound"
        private const val MAX_FILE_BYTES = 50L * 1024L * 1024L // 50 MB
        private const val MAX_FILE_COUNT = 10
        private const val EXTRA_SHORTCUT_ID = "android.intent.extra.shortcut.ID"
    }

    private val appContext: Context = activity.applicationContext
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var initialPayload: Map<String, Any?>? = null
    private var inboundSink: EventChannel.EventSink? = null

    fun attachToEngine(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            METHODS_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialShare" -> {
                    val payload = initialPayload
                    initialPayload = null
                    result.success(payload)
                }
                "clearInboundCache" -> {
                    ioExecutor.execute {
                        clearInboundCacheSync()
                        mainHandler.post { result.success(true) }
                    }
                }
                "shareOutbound" -> {
                    val text = call.argument<String>("text")
                    val title = call.argument<String>("title")
                    val filePaths = call.argument<List<String>>("filePaths") ?: emptyList()
                    val mimeType = call.argument<String>("mimeType") ?: "text/plain"
                    val ok = launchOutboundShare(text, title, filePaths, mimeType)
                    result.success(ok)
                }
                "pushDirectShareContact" -> {
                    val id = call.argument<String>("id")
                    val name = call.argument<String>("name")
                    val avatarPath = call.argument<String>("avatarPath")
                    if (id.isNullOrBlank() || name.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        ioExecutor.execute {
                            val ok = pushDirectShareShortcut(id, name, avatarPath)
                            mainHandler.post { result.success(ok) }
                        }
                    }
                }
                "clearDirectShareContacts" -> {
                    ioExecutor.execute {
                        try {
                            ShortcutManagerCompat.removeAllDynamicShortcuts(appContext)
                            mainHandler.post { result.success(true) }
                        } catch (_: Exception) {
                            mainHandler.post { result.success(false) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENTS_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                inboundSink = events
            }

            override fun onCancel(arguments: Any?) {
                inboundSink = null
            }
        })
    }

    fun handleInitialIntent(intent: Intent?) {
        val launchedFromHistory =
            intent != null && (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        if (intent == null || launchedFromHistory || !isShareIntent(intent)) {
            // Purge stale inbound cache on normal or Recents cold launches.
            ioExecutor.execute { clearInboundCacheSync() }
            return
        }
        parseShareIntentAsync(intent, isInitial = true)
    }

    fun handleNewIntent(intent: Intent?) {
        if (intent == null || !isShareIntent(intent)) return
        parseShareIntentAsync(intent, isInitial = false)
    }

    fun dispose() {
        inboundSink = null
        ioExecutor.shutdownNow()
    }

    private fun isShareIntent(intent: Intent): Boolean {
        val action = intent.action
        return action == Intent.ACTION_SEND || action == Intent.ACTION_SEND_MULTIPLE
    }

    private fun parseShareIntentAsync(intent: Intent, isInitial: Boolean) {
        val target = resolveTarget(intent)
        val shortcutId = intent.getStringExtra(EXTRA_SHORTCUT_ID)
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)
        val action = intent.action

        val uris = mutableListOf<Uri>()
        if (action == Intent.ACTION_SEND) {
            getParcelableUri(intent, Intent.EXTRA_STREAM)?.let { uris.add(it) }
        } else if (action == Intent.ACTION_SEND_MULTIPLE) {
            getParcelableUriList(intent, Intent.EXTRA_STREAM)?.let { uris.addAll(it) }
        }

        ioExecutor.execute {
            val copiedFiles = mutableListOf<Map<String, Any?>>()
            var skippedCount = 0
            var skippedOversizeCount = 0

            val cappedUris = if (uris.size > MAX_FILE_COUNT) {
                skippedCount += uris.size - MAX_FILE_COUNT
                uris.take(MAX_FILE_COUNT)
            } else {
                uris
            }

            for (uri in cappedUris) {
                when (val outcome = copyUriToCache(uri)) {
                    is CopyOutcome.Success -> copiedFiles.add(outcome.fileMap)
                    CopyOutcome.Oversize -> skippedOversizeCount++
                    CopyOutcome.Failed -> skippedCount++
                }
            }

            val payload = mapOf<String, Any?>(
                "target" to target,
                "shortcutId" to shortcutId,
                "text" to text,
                "subject" to subject,
                "files" to copiedFiles,
                "skippedCount" to skippedCount,
                "skippedOversizeCount" to skippedOversizeCount,
            )

            mainHandler.post {
                if (isInitial && inboundSink == null) {
                    initialPayload = payload
                } else if (inboundSink != null) {
                    inboundSink?.success(payload)
                } else {
                    initialPayload = payload
                }
            }
        }
    }

    private fun resolveTarget(intent: Intent): String {
        val className = intent.component?.className ?: ""
        return when {
            className.endsWith("ShareToStoryAlias") -> "story"
            className.endsWith("ShareToPostAlias") -> "post"
            else -> "chat"
        }
    }

    private sealed class CopyOutcome {
        data class Success(val fileMap: Map<String, Any?>) : CopyOutcome()
        data object Oversize : CopyOutcome()
        data object Failed : CopyOutcome()
    }

    private fun copyUriToCache(uri: Uri): CopyOutcome {
        return try {
            val resolver = appContext.contentResolver
            val mimeType = resolver.getType(uri) ?: "application/octet-stream"
            var displayName = "shared_${UUID.randomUUID().toString().take(8)}"
            var declaredSize = -1L

            resolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (nameIdx >= 0) {
                        val rawName = cursor.getString(nameIdx)
                        if (!rawName.isNullOrBlank()) {
                            displayName = rawName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
                        }
                    }
                    val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) {
                        declaredSize = cursor.getLong(sizeIdx)
                    }
                }
            }

            if (declaredSize > MAX_FILE_BYTES) {
                return CopyOutcome.Oversize
            }

            val cacheDir = File(appContext.cacheDir, INBOUND_CACHE_DIR).apply {
                if (!exists()) mkdirs()
            }
            val outFile = File(cacheDir, "${UUID.randomUUID().toString().take(8)}_$displayName")

            var totalBytes = 0L
            resolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    val buffer = ByteArray(16 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        totalBytes += read
                        if (totalBytes > MAX_FILE_BYTES) {
                            output.flush()
                            outFile.delete()
                            return CopyOutcome.Oversize
                        }
                        output.write(buffer, 0, read)
                    }
                }
            } ?: return CopyOutcome.Failed

            CopyOutcome.Success(
                mapOf(
                    "path" to outFile.absolutePath,
                    "name" to displayName,
                    "mimeType" to mimeType,
                    "sizeBytes" to totalBytes,
                ),
            )
        } catch (_: Exception) {
            CopyOutcome.Failed
        }
    }

    private fun clearInboundCacheSync() {
        try {
            val dir = File(appContext.cacheDir, INBOUND_CACHE_DIR)
            if (dir.exists()) {
                dir.listFiles()?.forEach { it.delete() }
            }
        } catch (_: Exception) {
            // Best-effort cleanup.
        }
    }

    private fun launchOutboundShare(
        text: String?,
        title: String?,
        filePaths: List<String>,
        mimeType: String,
    ): Boolean {
        return try {
            val authority = "${appContext.packageName}.fileprovider"
            val uris = ArrayList<Uri>()
            for (path in filePaths) {
                val file = File(path)
                if (file.exists()) {
                    uris.add(FileProvider.getUriForFile(appContext, authority, file))
                }
            }

            val shareIntent = if (uris.size > 1) {
                Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                    type = mimeType
                    putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                }
            } else {
                Intent(Intent.ACTION_SEND).apply {
                    type = if (uris.isEmpty()) "text/plain" else mimeType
                    if (uris.size == 1) {
                        putExtra(Intent.EXTRA_STREAM, uris.first())
                    }
                }
            }

            if (!text.isNullOrBlank()) {
                shareIntent.putExtra(Intent.EXTRA_TEXT, text)
            }
            if (!title.isNullOrBlank()) {
                shareIntent.putExtra(Intent.EXTRA_TITLE, title)
                shareIntent.putExtra(Intent.EXTRA_SUBJECT, title)
            }
            if (uris.isNotEmpty()) {
                shareIntent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                shareIntent.clipData = ClipData.newUri(
                    appContext.contentResolver,
                    title ?: "Shared media",
                    uris.first(),
                )
            }

            val chooser = Intent.createChooser(shareIntent, title ?: "Share")
            activity.startActivity(chooser)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun pushDirectShareShortcut(
        id: String,
        name: String,
        avatarPath: String?,
    ): Boolean {
        return try {
            val intent = Intent(appContext, MainActivity::class.java).apply {
                action = Intent.ACTION_SEND
                putExtra(EXTRA_SHORTCUT_ID, id)
            }
            val builder = ShortcutInfoCompat.Builder(appContext, id)
                .setShortLabel(name)
                .setLongLabel(name)
                .setLongLived(true)
                .setCategories(setOf(SHARE_TARGET_CATEGORY))
                .setIntent(intent)

            if (!avatarPath.isNullOrBlank()) {
                val file = File(avatarPath)
                if (file.exists()) {
                    BitmapFactory.decodeFile(file.absolutePath)?.let { bmp ->
                        builder.setIcon(IconCompat.createWithBitmap(bmp))
                    }
                }
            }

            ShortcutManagerCompat.pushDynamicShortcut(appContext, builder.build())
            true
        } catch (_: Exception) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun getParcelableUri(intent: Intent, key: String): Uri? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(key, Uri::class.java)
        } else {
            intent.getParcelableExtra(key)
        }
    }

    @Suppress("DEPRECATION")
    private fun getParcelableUriList(intent: Intent, key: String): ArrayList<Uri>? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(key, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra(key)
        }
    }
}
