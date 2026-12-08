package com.example.vibe_play

import android.Manifest
import android.content.ContentUris
import android.content.ContentResolver
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val audioChannel = "com.example.vibe_play/audio"
    private val videoChannel = "com.example.vibe_play/video"
    private val videoPermissionRequest = 8314
    private var pendingVideoPermissionResult: MethodChannel.Result? = null
    private val mediaExecutor = Executors.newFixedThreadPool(2)
    private val audioUriExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configureAudioChannel(flutterEngine)
        configureVideoChannel(flutterEngine)
    }

    private fun configureAudioChannel(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            audioChannel
        ).setMethodCallHandler { call, result ->
            if (call.method != "getAudioUri") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val songId = call.argument<String>("id")
            val filePath = call.argument<String>("filePath")
            if (songId == null || filePath == null) {
                result.error(
                    "INVALID_ARGUMENT",
                    "Song ID or file path is missing.",
                    null
                )
                return@setMethodCallHandler
            }

            audioUriExecutor.execute {
                try {
                    val collectionUri = if (Build.VERSION.SDK_INT >= 29) {
                        MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
                    } else {
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                    }
                    val selection = "${MediaStore.Audio.Media._ID} = ? AND " +
                        "${MediaStore.Audio.Media.DATA} = ?"
                    val cursor = contentResolver.query(
                        collectionUri,
                        arrayOf(MediaStore.Audio.Media._ID),
                        selection,
                        arrayOf(songId, filePath),
                        null
                    )
                    if (cursor == null) {
                        runOnUiThread {
                            result.error(
                                "QUERY_FAILED",
                                "Could not query Android MediaStore.",
                                null
                            )
                        }
                        return@execute
                    }

                    val audioUri = cursor.use { resultCursor ->
                        if (!resultCursor.moveToFirst()) {
                            null
                        } else {
                            val id = resultCursor.getLong(
                                resultCursor.getColumnIndexOrThrow(
                                    MediaStore.Audio.Media._ID
                                )
                            )
                            ContentUris.withAppendedId(collectionUri, id).toString()
                        }
                    }
                    runOnUiThread {
                        if (audioUri == null) {
                            result.error(
                                "SONG_NOT_FOUND",
                                "Could not find this song in MediaStore.",
                                null
                            )
                        } else {
                            result.success(audioUri)
                        }
                    }
                } catch (error: Exception) {
                    runOnUiThread {
                        result.error("MEDIASTORE_ERROR", error.message, null)
                    }
                }
            }
        }
    }

    private fun configureVideoChannel(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            videoChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> requestVideoPermission(result)
                "scanVideos" -> {
                    if (videoPermissionStatus() == "denied") {
                        result.error(
                            "PERMISSION_DENIED",
                            "Video access was not granted.",
                            null
                        )
                    } else {
                        mediaExecutor.execute {
                            try {
                                val offset = (call.argument<Number>("offset") ?: 0).toInt()
                                val limit = (call.argument<Number>("limit") ?: 200).toInt()
                                val videos = queryVideos(offset, limit)
                                runOnUiThread { result.success(videos) }
                            } catch (error: Exception) {
                                runOnUiThread {
                                    result.error("VIDEO_SCAN_FAILED", error.message, null)
                                }
                            }
                        }
                    }
                }
                "getThumbnail" -> {
                    val id = call.argument<String>("id")
                    val uri = call.argument<String>("uri")
                    if (id == null || uri == null) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "Video ID or URI is missing.",
                            null
                        )
                    } else {
                        mediaExecutor.execute {
                            val thumbnail = try {
                                loadVideoThumbnail(id, uri)
                            } catch (_: Exception) {
                                null
                            }
                            runOnUiThread { result.success(thumbnail) }
                        }
                    }
                }
                "openAppSettings" -> {
                    startActivity(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName")
                        )
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun requestVideoPermission(result: MethodChannel.Result) {
        val currentStatus = videoPermissionStatus()
        if (currentStatus != "denied") {
            result.success(currentStatus)
            return
        }

        val permissions = when {
            Build.VERSION.SDK_INT >= 34 -> arrayOf(
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED
            )
            Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_VIDEO)
            else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        pendingVideoPermissionResult = result
        requestPermissions(permissions, videoPermissionRequest)
    }

    private fun videoPermissionStatus(): String {
        return when {
            Build.VERSION.SDK_INT >= 34 && checkSelfPermission(
                Manifest.permission.READ_MEDIA_VIDEO
            ) == PackageManager.PERMISSION_GRANTED -> "granted"
            Build.VERSION.SDK_INT >= 34 && checkSelfPermission(
                Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED
            ) == PackageManager.PERMISSION_GRANTED -> "limited"
            Build.VERSION.SDK_INT >= 33 && checkSelfPermission(
                Manifest.permission.READ_MEDIA_VIDEO
            ) == PackageManager.PERMISSION_GRANTED -> "granted"
            Build.VERSION.SDK_INT < 33 && checkSelfPermission(
                Manifest.permission.READ_EXTERNAL_STORAGE
            ) == PackageManager.PERMISSION_GRANTED -> "granted"
            else -> "denied"
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == videoPermissionRequest) {
            pendingVideoPermissionResult?.success(videoPermissionStatus())
            pendingVideoPermissionResult = null
        }
    }

    private fun queryVideos(offset: Int, limit: Int): List<Map<String, Any?>> {
        val collectionUri = if (Build.VERSION.SDK_INT >= 29) {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        }
        val pathColumn = if (Build.VERSION.SDK_INT >= 29) {
            MediaStore.Video.Media.RELATIVE_PATH
        } else {
            MediaStore.Video.Media.DATA
        }
        val projection = arrayOf(
            MediaStore.Video.Media._ID,
            MediaStore.Video.Media.DISPLAY_NAME,
            MediaStore.Video.Media.TITLE,
            MediaStore.Video.Media.DURATION,
            MediaStore.Video.Media.SIZE,
            MediaStore.Video.Media.MIME_TYPE,
            MediaStore.Video.Media.DATE_ADDED,
            pathColumn
        )
        val videos = mutableListOf<Map<String, Any?>>()

        val selection = "${MediaStore.Video.Media.MIME_TYPE} LIKE ?"
        val selectionArgs = arrayOf("video/%")
        val cursor = if (Build.VERSION.SDK_INT >= 26) {
            val queryArgs = Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
                putStringArray(
                    ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS,
                    selectionArgs
                )
                putString(
                    ContentResolver.QUERY_ARG_SQL_SORT_ORDER,
                    "${MediaStore.Video.Media.DATE_ADDED} DESC"
                )
                putInt(ContentResolver.QUERY_ARG_LIMIT, limit.coerceAtLeast(1))
                putInt(ContentResolver.QUERY_ARG_OFFSET, offset.coerceAtLeast(0))
            }
            contentResolver.query(
                collectionUri,
                projection,
                queryArgs,
                null
            )
        } else {
            contentResolver.query(
                collectionUri,
                projection,
                selection,
                selectionArgs,
                "${MediaStore.Video.Media.DATE_ADDED} DESC LIMIT $limit OFFSET $offset"
            )
        }
        cursor?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
            val nameColumn = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
            val titleColumn = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.TITLE)
            val durationColumn = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
            val sizeColumn = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.SIZE)
            val mimeColumn = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.MIME_TYPE)
            val dateColumn = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATE_ADDED)
            val pathIndex = cursor.getColumnIndexOrThrow(pathColumn)

            while (cursor.moveToNext()) {
                val mimeType = cursor.getString(mimeColumn) ?: continue
                if (!mimeType.startsWith("video/")) continue
                val id = cursor.getLong(idColumn)
                val displayName = cursor.getString(nameColumn) ?: ""
                val title = cursor.getString(titleColumn)
                    ?.takeIf { it.isNotBlank() && it != "<unknown>" }
                    ?: displayName.substringBeforeLast('.', displayName)
                val uri = ContentUris.withAppendedId(collectionUri, id)

                videos.add(
                    mapOf(
                        "id" to id.toString(),
                        "uri" to uri.toString(),
                        "displayName" to displayName,
                        "title" to title,
                        "duration" to cursor.getLong(durationColumn),
                        "size" to cursor.getLong(sizeColumn),
                        "relativePath" to (cursor.getString(pathIndex) ?: ""),
                        "mimeType" to mimeType,
                        "dateAdded" to cursor.getLong(dateColumn)
                    )
                )
            }
        }
        return videos
    }

    private fun loadVideoThumbnail(idValue: String, uriValue: String): ByteArray? {
        val id = idValue.toLongOrNull() ?: return null
        val bitmap = if (Build.VERSION.SDK_INT >= 29) {
            contentResolver.loadThumbnail(Uri.parse(uriValue), Size(320, 180), null)
        } else {
            MediaStore.Video.Thumbnails.getThumbnail(
                contentResolver,
                id,
                MediaStore.Video.Thumbnails.MINI_KIND,
                null
            )
        } ?: return null

        return ByteArrayOutputStream().use { output ->
            bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 78, output)
            bitmap.recycle()
            output.toByteArray()
        }
    }

    override fun onDestroy() {
        mediaExecutor.shutdownNow()
        audioUriExecutor.shutdownNow()
        super.onDestroy()
    }
}
