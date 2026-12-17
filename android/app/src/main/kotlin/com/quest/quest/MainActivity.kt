package com.quest.quest

import android.media.MediaScannerConnection
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val STORAGE_CHANNEL = "com.quest.quest/storage"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
    }
}
