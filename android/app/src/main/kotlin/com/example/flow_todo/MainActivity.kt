package com.example.flow_todo

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "flow/notification_sound")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Copies a sound into the public Notifications/Flow folder via
                    // MediaStore and returns its content://media URI. The system can
                    // always read MediaStore audio, so the sound keeps playing after a
                    // reboot even if the app is never opened. Android 10+ only.
                    "publishSound" -> {
                        val path = call.argument<String>("path")
                        if (path == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            val uri = try {
                                publishToMediaStore(File(path))
                            } catch (e: Exception) {
                                null
                            }
                            runOnUiThread { result.success(uri?.toString()) }
                        }.start()
                    }
                    // Fallback for older Android: lets the system UI read a sound
                    // served by our private FileProvider.
                    "grantSoundUri" -> {
                        val uriString = call.argument<String>("uri")
                        if (uriString == null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val uri = Uri.parse(uriString)
                        var granted = false
                        for (pkg in listOf("com.android.systemui", "android")) {
                            try {
                                grantUriPermission(pkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                granted = true
                            } catch (_: Exception) {
                            }
                        }
                        result.success(granted)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun publishToMediaStore(src: File): Uri? {
        if (!src.exists() || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val resolver = contentResolver
        val collection = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val relativePath = "${Environment.DIRECTORY_NOTIFICATIONS}/Flow/"
        val name = src.name

        // Reuse an existing copy (same name and size) so the URI, and therefore
        // the notification channel, stays stable across schedules.
        resolver.query(
            collection,
            arrayOf(MediaStore.MediaColumns._ID, MediaStore.MediaColumns.SIZE),
            "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} = ?",
            arrayOf(relativePath, name),
            null
        )?.use { c ->
            while (c.moveToNext()) {
                val id = c.getLong(0)
                val size = c.getLong(1)
                val existing = Uri.withAppendedPath(collection, id.toString())
                if (size == src.length()) return existing
                resolver.delete(existing, null, null) // stale copy we own; replace it
            }
        }

        val ext = name.substringAfterLast('.', "").lowercase()
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "audio/*"
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
            put(MediaStore.Audio.Media.IS_NOTIFICATION, 1)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(collection, values) ?: return null
        try {
            resolver.openOutputStream(uri)?.use { out -> src.inputStream().use { it.copyTo(out) } }
                ?: throw IllegalStateException("no output stream")
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            return null
        }
        return uri
    }
}
