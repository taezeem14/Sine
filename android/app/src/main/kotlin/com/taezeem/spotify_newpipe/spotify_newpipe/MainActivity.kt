package com.taezeem.spotify_newpipe.spotify_newpipe

import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Size
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors
import kotlin.math.sqrt

class MainActivity : AudioServiceActivity(), SensorEventListener {
    private val WIDGET_CHANNEL = "com.taezeem.spotify_newpipe/widget"
    private val GESTURE_CHANNEL = "com.taezeem.spotify_newpipe/gestures"
    private val STORAGE_CHANNEL = "com.taezeem.spotify_newpipe/storage"
    private val DSP_CHANNEL = "com.taezeem.spotify_newpipe/dsp"

    companion object {
        private const val REQ_SAVE_JSON = 9101
        private const val REQ_PICK_JSON = 9102
        private val artworkExecutor = Executors.newFixedThreadPool(3) { r ->
            Thread(r, "sine-local-art").apply { isDaemon = true }
        }
        private val COVER_CANDIDATES = arrayOf(
            "cover.jpg", "cover.jpeg", "cover.png",
            "folder.jpg", "folder.jpeg", "folder.png",
            "album.jpg", "album.png", "albumart.jpg", "front.jpg"
        )
    }

    private var gestureChannel: MethodChannel? = null
    private var sensorManager: SensorManager? = null
    private var accelerometer: Sensor? = null

    private var isShakeToSkipEnabled = false
    private var isFlipToPauseEnabled = false

    private var lastShakeTime = 0L
    private var isFlippedDown = false

    private var pendingSaveContent: String? = null
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingPickResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1. Home Screen Widget & Media Opener Channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    val title = call.argument<String>("title")
                    val artist = call.argument<String>("artist")
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                    val artworkUrl = call.argument<String>("artworkUrl")

                    SineMusicWidgetProvider.updateAllWidgets(context, title, artist, isPlaying, artworkUrl)
                    result.success(true)
                }
                "openVideo" -> {
                    val filePath = call.argument<String>("filePath")
                    if (!filePath.isNullOrBlank()) {
                        val file = File(filePath)
                        if (file.exists()) {
                            try {
                                val uri = FileProvider.getUriForFile(
                                    context,
                                    "${context.packageName}.fileprovider",
                                    file
                                )
                                val intent = Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(uri, "video/*")
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                val chooser = Intent.createChooser(intent, "Play Video with").apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                context.startActivity(chooser)
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("OPEN_ERROR", e.message, null)
                            }
                        } else {
                            result.error("FILE_NOT_FOUND", "Video file does not exist at: $filePath", null)
                        }
                    } else {
                        result.error("INVALID_PATH", "filePath argument is missing", null)
                    }
                }
                "scanMediaFile" -> {
                    val filePath = call.argument<String>("filePath")
                    if (!filePath.isNullOrBlank()) {
                        MediaScannerConnection.scanFile(
                            context,
                            arrayOf(filePath),
                            null
                        ) { _, _ -> }
                        result.success(true)
                    } else {
                        result.error("INVALID_PATH", "filePath argument is missing", null)
                    }
                }
                "openImage" -> {
                    val filePath = call.argument<String>("filePath")
                    if (!filePath.isNullOrBlank()) {
                        val file = File(filePath)
                        if (file.exists()) {
                            try {
                                val uri = FileProvider.getUriForFile(
                                    context,
                                    "${context.packageName}.fileprovider",
                                    file
                                )
                                val intent = Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(uri, "image/*")
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                val chooser = Intent.createChooser(intent, "View Image with").apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                context.startActivity(chooser)
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("OPEN_ERROR", e.message, null)
                            }
                        } else {
                            result.error("FILE_NOT_FOUND", "Image file does not exist at: $filePath", null)
                        }
                    } else {
                        result.error("INVALID_PATH", "filePath argument is missing", null)
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        // 2. Motion Sensors Gesture Channel (Shake to Skip & Flip to Pause)
        gestureChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, GESTURE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "setShakeToSkipEnabled" -> {
                        isShakeToSkipEnabled = call.argument<Boolean>("enabled") ?: false
                        syncSensorListener()
                        result.success(true)
                    }
                    "setFlipToPauseEnabled" -> {
                        isFlipToPauseEnabled = call.argument<Boolean>("enabled") ?: false
                        syncSensorListener()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // 3. Native Hardware DSP Bridge (BassBoost low-shelf & Spatial Virtualizer)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DSP_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "configureNativeDsp" -> {
                    val bassEnabled = call.argument<Boolean>("bassEnabled") ?: false
                    val bassStrength = call.argument<Int>("bassStrength") ?: 0
                    val virtualizerEnabled = call.argument<Boolean>("virtualizerEnabled") ?: false
                    val virtualizerStrength = call.argument<Int>("virtualizerStrength") ?: 0
                    val forceRebind = call.argument<Boolean>("forceRebind") ?: false
                    com.ryanheise.just_audio.SineDspBridge.setNativeDspTuning(
                        bassEnabled,
                        bassStrength,
                        virtualizerEnabled,
                        virtualizerStrength,
                        forceRebind
                    )
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // 4. Native Storage & MediaStore Bridge (SAF Export/Import, File Share & Device Audio Query)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, STORAGE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "queryDeviceAudio" -> {
                    Thread {
                        try {
                            val tracks = queryAllDeviceAudioFiles()
                            runOnUiThread { result.success(tracks) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("MEDIASTORE_ERROR", e.message, null) }
                        }
                    }.start()
                }
                "extractLocalArtwork" -> {
                    val id = call.argument<String>("id") ?: ""
                    val contentUri = call.argument<String>("contentUri")
                    val filePath = call.argument<String>("filePath")
                    val albumId = (call.argument<Number>("albumId"))?.toLong() ?: 0L
                    artworkExecutor.execute {
                        try {
                            val artPath = extractAndCacheLocalArtwork(id, contentUri, filePath, albumId)
                            runOnUiThread { result.success(artPath) }
                        } catch (_: Exception) {
                            runOnUiThread { result.success(null) }
                        }
                    }
                }
                "clearLocalArtworkCache" -> {
                    val full = call.argument<Boolean>("full") ?: false
                    artworkExecutor.execute {
                        try {
                            val artDir = File(context.cacheDir, "local_artwork")
                            if (artDir.exists()) {
                                artDir.listFiles()?.forEach { f ->
                                    if (full || f.name.endsWith(".none")) {
                                        try { f.delete() } catch (_: Exception) {}
                                    }
                                }
                            }
                        } catch (_: Exception) {}
                        runOnUiThread { result.success(true) }
                    }
                }
                "saveDocumentJson" -> {
                    val fileName = call.argument<String>("fileName") ?: "sine_export.json"
                    val content = call.argument<String>("content") ?: ""
                    try {
                        pendingSaveResult?.success(mapOf("saved" to false, "cancelled" to true))
                        pendingSaveContent = content
                        pendingSaveResult = result

                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_SAVE_JSON)
                    } catch (e: Exception) {
                        pendingSaveContent = null
                        pendingSaveResult = null
                        result.error("SAF_SAVE_ERROR", e.message, null)
                    }
                }
                "pickDocumentJson" -> {
                    try {
                        pendingPickResult?.success(null)
                        pendingPickResult = result

                        // Use */* with CATEGORY_OPENABLE so OEM file managers (Samsung, Xiaomi, Vivo)
                        // never grey out .json files whose MIME type was indexed as octet-stream/unknown.
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_JSON)
                    } catch (e: Exception) {
                        pendingPickResult = null
                        result.error("SAF_PICK_ERROR", e.message, null)
                    }
                }
                "shareFile" -> {
                    val filePath = call.argument<String>("filePath")
                    val shareTitle = call.argument<String>("title") ?: "Share Sine JSON"
                    val mimeType = call.argument<String>("mimeType") ?: "application/json"
                    if (!filePath.isNullOrBlank()) {
                        val file = File(filePath)
                        if (file.exists()) {
                            try {
                                val uri = FileProvider.getUriForFile(
                                    context,
                                    "${context.packageName}.fileprovider",
                                    file
                                )
                                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = mimeType
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                val chooser = Intent.createChooser(sendIntent, shareTitle).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                context.startActivity(chooser)
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("SHARE_ERROR", e.message, null)
                            }
                        } else {
                            result.error("FILE_NOT_FOUND", "File does not exist at $filePath", null)
                        }
                    } else {
                        result.error("INVALID_PATH", "filePath is required", null)
                    }
                }
                "scanMediaFile" -> {
                    val filePath = call.argument<String>("filePath")
                    val mimeType = call.argument<String>("mimeType")
                    if (!filePath.isNullOrBlank()) {
                        MediaScannerConnection.scanFile(
                            context,
                            arrayOf(filePath),
                            if (mimeType != null) arrayOf(mimeType) else null,
                            null
                        )
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "saveMediaToPublicCollection" -> {
                    val filePath = call.argument<String>("filePath")
                    val fileName = call.argument<String>("fileName") ?: "sine_media"
                    val mimeType = call.argument<String>("mimeType") ?: "audio/mp4"
                    val isVideo = call.argument<Boolean>("isVideo") ?: false
                    if (filePath.isNullOrBlank()) {
                        result.success(null)
                    } else {
                        Thread {
                            try {
                                val savedUri = exportMediaToPublicStore(filePath, fileName, mimeType, isVideo)
                                runOnUiThread { result.success(savedUri) }
                            } catch (_: Exception) {
                                runOnUiThread { result.success(null) }
                            }
                        }.start()
                    }
                }
                else -> result.notImplemented()
            }
        }

        sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        accelerometer = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    }

    private fun resolveDisplayName(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)
                        if (!name.isNullOrBlank()) return name
                    }
                }
            }
        } catch (_: Exception) {}
        return uri.lastPathSegment ?: "selected_file.json"
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == REQ_SAVE_JSON) {
            val cb = pendingSaveResult
            val content = pendingSaveContent
            pendingSaveResult = null
            pendingSaveContent = null

            if (cb == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null || content == null) {
                cb.success(mapOf("saved" to false, "cancelled" to true))
                return
            }

            val targetUri = data.data!!
            Thread {
                try {
                    contentResolver.openOutputStream(targetUri, "wt")?.use { out ->
                        out.write(content.toByteArray(Charsets.UTF_8))
                        out.flush()
                    } ?: contentResolver.openOutputStream(targetUri)?.use { out ->
                        out.write(content.toByteArray(Charsets.UTF_8))
                        out.flush()
                    } ?: throw IllegalStateException("Could not open output stream for selected destination")

                    val name = resolveDisplayName(targetUri)
                    runOnUiThread {
                        cb.success(
                            mapOf(
                                "saved" to true,
                                "cancelled" to false,
                                "uri" to targetUri.toString(),
                                "name" to name
                            )
                        )
                    }
                } catch (e: Exception) {
                    runOnUiThread {
                        cb.error("SAF_WRITE_FAILED", e.message, null)
                    }
                }
            }.start()
            return
        }

        if (requestCode == REQ_PICK_JSON) {
            val cb = pendingPickResult
            pendingPickResult = null
            if (cb == null) return

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                cb.success(null)
                return
            }

            val pickedUri = data.data!!
            Thread {
                try {
                    val text = contentResolver.openInputStream(pickedUri)?.bufferedReader(Charsets.UTF_8)?.use {
                        it.readText()
                    } ?: throw IllegalStateException("Unable to read selected file")
                    val name = resolveDisplayName(pickedUri)
                    runOnUiThread {
                        cb.success(
                            mapOf(
                                "name" to name,
                                "uri" to pickedUri.toString(),
                                "content" to text
                            )
                        )
                    }
                } catch (e: Exception) {
                    runOnUiThread {
                        cb.error("SAF_READ_FAILED", e.message, null)
                    }
                }
            }.start()
            return
        }
    }

    private fun queryAllDeviceAudioFiles(): List<Map<String, Any>> {
        val results = mutableListOf<Map<String, Any>>()
        val seenIds = HashSet<Long>()

        val collectionUri: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }

        @Suppress("DEPRECATION")
        val projectionList = mutableListOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.SIZE
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projectionList.add(MediaStore.MediaColumns.VOLUME_NAME)
            projectionList.add(MediaStore.MediaColumns.IS_PENDING)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            projectionList.add(MediaStore.MediaColumns.IS_TRASHED)
        }
        val projection = projectionList.toTypedArray()

        val sortOrder = "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC"
        val artDir = File(context.cacheDir, "local_artwork").apply { mkdirs() }
        val folderCoverCache = HashMap<String, String>()

        contentResolver.query(collectionUri, projection, null, null, sortOrder)?.use { cursor ->
            val idCol = cursor.getColumnIndex(MediaStore.Audio.Media._ID)
            val titleCol = cursor.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val artistCol = cursor.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val albumCol = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val albumIdCol = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID)
            val mimeCol = cursor.getColumnIndex(MediaStore.Audio.Media.MIME_TYPE)
            val durCol = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION)
            @Suppress("DEPRECATION")
            val dataCol = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
            val nameCol = cursor.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
            val sizeCol = cursor.getColumnIndex(MediaStore.Audio.Media.SIZE)
            val volCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                cursor.getColumnIndex(MediaStore.MediaColumns.VOLUME_NAME)
            } else -1
            val pendingCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                cursor.getColumnIndex(MediaStore.MediaColumns.IS_PENDING)
            } else -1
            val trashedCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                cursor.getColumnIndex(MediaStore.MediaColumns.IS_TRASHED)
            } else -1

            while (cursor.moveToNext()) {
                if (idCol < 0) continue
                if (pendingCol >= 0 && cursor.getInt(pendingCol) != 0) continue
                if (trashedCol >= 0 && cursor.getInt(trashedCol) != 0) continue
                val id = cursor.getLong(idCol)
                if (!seenIds.add(id)) continue

                val dataPath = if (dataCol >= 0) (cursor.getString(dataCol) ?: "") else ""
                if (dataPath.startsWith("/system/") || (dataPath.contains("/ringtones/", ignoreCase = true) && dataPath.startsWith("/product/"))) {
                    continue
                }

                val sizeBytes = if (sizeCol >= 0) cursor.getLong(sizeCol) else 0L
                val durationMs = if (durCol >= 0) cursor.getLong(durCol) else 0L
                if (sizeBytes <= 0L) continue

                // Skip tiny UI click / notification sound effects (< 4s) or empty stubs
                if (durationMs in 1..3999) continue
                if (durationMs <= 0L && sizeBytes <= 24576L) continue

                val displayName = if (nameCol >= 0) (cursor.getString(nameCol) ?: "") else ""
                val rawTitle = if (titleCol >= 0) (cursor.getString(titleCol) ?: "") else ""
                val rawArtist = if (artistCol >= 0) (cursor.getString(artistCol) ?: "") else ""
                val rawAlbum = if (albumCol >= 0) (cursor.getString(albumCol) ?: "") else ""
                val albumId = if (albumIdCol >= 0) cursor.getLong(albumIdCol) else 0L
                val mimeType = if (mimeCol >= 0) (cursor.getString(mimeCol) ?: "") else ""

                val baseContentUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && volCol >= 0) {
                    val volName = cursor.getString(volCol)
                    if (!volName.isNullOrBlank()) {
                        MediaStore.Audio.Media.getContentUri(volName)
                    } else {
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                    }
                } else {
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                }
                val contentUri = ContentUris.withAppendedId(baseContentUri, id).toString()

                // Fast 0-ms pre-check for already-cached track/album artwork or sibling folder cover
                var cachedArtPath = ""
                val cachedTrackFile = File(artDir, "track_media_$id.jpg")
                if (cachedTrackFile.exists() && cachedTrackFile.length() > 64L) {
                    cachedArtPath = cachedTrackFile.absolutePath
                } else if (albumId > 0L) {
                    val cachedAlbumFile = File(artDir, "album_$albumId.jpg")
                    if (cachedAlbumFile.exists() && cachedAlbumFile.length() > 64L) {
                        cachedArtPath = cachedAlbumFile.absolutePath
                    }
                }
                if (cachedArtPath.isEmpty() && dataPath.isNotEmpty()) {
                    try {
                        val parentPath = File(dataPath).parent
                        if (!parentPath.isNullOrBlank()) {
                            val cachedFolder = folderCoverCache.getOrPut(parentPath) {
                                findSiblingCoverInFolder(File(parentPath)) ?: ""
                            }
                            if (cachedFolder.isNotEmpty()) {
                                cachedArtPath = cachedFolder
                            }
                        }
                    } catch (_: Exception) {}
                }

                results.add(
                    mapOf(
                        "id" to "media_$id",
                        "title" to rawTitle,
                        "artist" to rawArtist,
                        "album" to rawAlbum,
                        "albumId" to albumId,
                        "mimeType" to mimeType,
                        "displayName" to displayName,
                        "durationMs" to durationMs,
                        "sizeBytes" to sizeBytes,
                        "filePath" to dataPath,
                        "contentUri" to contentUri,
                        "artworkPath" to cachedArtPath
                    )
                )
            }
        }

        return results
    }

    private fun findSiblingCoverInFolder(dir: File): String? {
        try {
            if (!dir.exists() || !dir.isDirectory) return null
            for (candidate in COVER_CANDIDATES) {
                val f = File(dir, candidate)
                if (f.exists() && f.isFile && f.length() > 128L) {
                    return f.absolutePath
                }
            }
        } catch (_: Exception) {}
        return null
    }

    private fun decodeScaledBitmap(bytes: ByteArray, maxDim: Int = 600): Bitmap? {
        if (bytes.isEmpty()) return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sampleSize = 1
        while (bounds.outWidth / sampleSize > maxDim * 2 || bounds.outHeight / sampleSize > maxDim * 2) {
            sampleSize *= 2
        }
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts) ?: return null
        if (decoded.width <= maxDim && decoded.height <= maxDim) {
            return decoded
        }
        val ratio = minOf(maxDim.toFloat() / decoded.width.toFloat(), maxDim.toFloat() / decoded.height.toFloat())
        val targetW = (decoded.width * ratio).toInt().coerceAtLeast(1)
        val targetH = (decoded.height * ratio).toInt().coerceAtLeast(1)
        val scaled = Bitmap.createScaledBitmap(decoded, targetW, targetH, true)
        if (scaled != decoded) {
            decoded.recycle()
        }
        return scaled
    }

    private fun writeBitmapAtomically(bitmap: Bitmap, destFile: File): Boolean {
        val tmpFile = File(destFile.parentFile, "${destFile.name}.${Thread.currentThread().id}.tmp")
        return try {
            FileOutputStream(tmpFile).use { out ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
                out.flush()
            }
            if (tmpFile.exists() && tmpFile.length() > 64L) {
                if (destFile.exists()) destFile.delete()
                if (!tmpFile.renameTo(destFile)) {
                    tmpFile.copyTo(destFile, overwrite = true)
                    tmpFile.delete()
                }
                true
            } else {
                tmpFile.delete()
                false
            }
        } catch (_: Exception) {
            try { tmpFile.delete() } catch (_: Exception) {}
            false
        }
    }

    private fun extractAndCacheLocalArtwork(
        rawId: String,
        contentUri: String?,
        filePath: String?,
        albumId: Long
    ): String? {
        val appCtx = applicationContext ?: this
        val artDir = File(appCtx.cacheDir, "local_artwork").apply { mkdirs() }
        val safeKey = (rawId.ifBlank { contentUri ?: filePath ?: "unknown" })
            .replace(Regex("[^a-zA-Z0-9_-]"), "_")
            .take(96)

        val trackFile = File(artDir, "track_$safeKey.jpg")
        if (trackFile.exists() && trackFile.length() > 64L) {
            return trackFile.absolutePath
        }

        val albumFile = if (albumId > 0L) File(artDir, "album_$albumId.jpg") else null
        val noneFile = File(artDir, "track_$safeKey.none")
        if (noneFile.exists() && (System.currentTimeMillis() - noneFile.lastModified()) < 10 * 60 * 1000L) {
            if (albumFile != null && albumFile.exists() && albumFile.length() > 64L) {
                return albumFile.absolutePath
            }
            return null
        }

        // 1. Embedded per-track cover art (FLAC METADATA_BLOCK_PICTURE, MP3 APIC, M4A/ALAC covr, OGG/OPUS)
        var bitmap: Bitmap? = null
        val retriever = MediaMetadataRetriever()
        try {
            var bound = false
            if (!contentUri.isNullOrBlank()) {
                try {
                    retriever.setDataSource(appCtx, Uri.parse(contentUri))
                    bound = true
                } catch (_: Exception) {}
            }
            if (!bound && !filePath.isNullOrBlank()) {
                try {
                    val f = File(filePath)
                    if (f.exists()) {
                        retriever.setDataSource(filePath)
                        bound = true
                    }
                } catch (_: Exception) {}
            }
            if (bound) {
                val pic = retriever.embeddedPicture
                if (pic != null && pic.isNotEmpty()) {
                    bitmap = decodeScaledBitmap(pic, 600)
                }
            }
        } catch (_: Exception) {
        } finally {
            try { retriever.release() } catch (_: Exception) {}
        }

        if (bitmap != null) {
            try {
                if (writeBitmapAtomically(bitmap, trackFile)) {
                    if (albumFile != null && !albumFile.exists()) {
                        try { trackFile.copyTo(albumFile, overwrite = false) } catch (_: Exception) {}
                    }
                    return trackFile.absolutePath
                }
            } finally {
                bitmap.recycle()
            }
        }

        // Check shared cached album cover before querying ContentResolver
        if (albumFile != null && albumFile.exists() && albumFile.length() > 64L) {
            return albumFile.absolutePath
        }

        // 2. Android 10+ ContentResolver.loadThumbnail on audio item URI
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && !contentUri.isNullOrBlank()) {
            try {
                val thumb = appCtx.contentResolver.loadThumbnail(Uri.parse(contentUri), Size(512, 512), null)
                if (writeBitmapAtomically(thumb, trackFile)) {
                    if (albumFile != null && !albumFile.exists()) {
                        try { trackFile.copyTo(albumFile, overwrite = false) } catch (_: Exception) {}
                    }
                    thumb.recycle()
                    return trackFile.absolutePath
                }
                thumb.recycle()
            } catch (_: Exception) {}
        }

        // 3. MediaStore Album Art URI (content://media/external/audio/albumart/<albumId>)
        if (albumId > 0L && albumFile != null) {
            val albumArtUri = ContentUris.withAppendedId(
                Uri.parse("content://media/external/audio/albumart"),
                albumId
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                try {
                    val thumb = appCtx.contentResolver.loadThumbnail(albumArtUri, Size(512, 512), null)
                    if (writeBitmapAtomically(thumb, albumFile)) {
                        thumb.recycle()
                        return albumFile.absolutePath
                    }
                    thumb.recycle()
                } catch (_: Exception) {}
            }
            try {
                val rawBytes = appCtx.contentResolver.openInputStream(albumArtUri)?.use { it.readBytes() }
                if (rawBytes != null && rawBytes.isNotEmpty()) {
                    val decoded = decodeScaledBitmap(rawBytes, 600)
                    if (decoded != null) {
                        try {
                            if (writeBitmapAtomically(decoded, albumFile)) {
                                return albumFile.absolutePath
                            }
                        } finally {
                            decoded.recycle()
                        }
                    }
                }
            } catch (_: Exception) {}
        }

        // 4. Sibling folder artwork (cover.jpg, folder.jpg, album.jpg, front.jpg)
        if (!filePath.isNullOrBlank()) {
            try {
                val parent = File(filePath).parentFile
                val siblingPath = if (parent != null) findSiblingCoverInFolder(parent) else null
                if (!siblingPath.isNullOrBlank()) {
                    val rawBytes = File(siblingPath).readBytes()
                    val decoded = decodeScaledBitmap(rawBytes, 600)
                    if (decoded != null) {
                        try {
                            val target = albumFile ?: trackFile
                            if (writeBitmapAtomically(decoded, target)) {
                                return target.absolutePath
                            }
                        } finally {
                            decoded.recycle()
                        }
                    }
                    return siblingPath
                }
            } catch (_: Exception) {}
        }

        try {
            noneFile.writeText("0")
        } catch (_: Exception) {}
        return null
    }

    private fun exportMediaToPublicStore(
        sourcePath: String,
        fileName: String,
        mimeType: String,
        isVideo: Boolean
    ): String? {
        val sourceFile = File(sourcePath)
        if (!sourceFile.exists() || sourceFile.length() <= 0L) return null

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            MediaScannerConnection.scanFile(context, arrayOf(sourcePath), arrayOf(mimeType), null)
            return null
        }

        val collectionUri = if (isVideo) {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        }
        val relativeDir = if (isVideo) {
            "${Environment.DIRECTORY_MOVIES}/Sine-Videos"
        } else {
            "${Environment.DIRECTORY_MUSIC}/Sine-Music"
        }

        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativeDir)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }

        val itemUri = contentResolver.insert(collectionUri, values) ?: return null
        return try {
            contentResolver.openOutputStream(itemUri)?.use { out ->
                sourceFile.inputStream().use { input ->
                    input.copyTo(out)
                }
            } ?: throw IllegalStateException("Failed to open MediaStore output stream")

            val doneValues = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            contentResolver.update(itemUri, doneValues, null, null)
            itemUri.toString()
        } catch (_: Exception) {
            try {
                contentResolver.delete(itemUri, null, null)
            } catch (_: Exception) {}
            null
        }
    }

    private fun syncSensorListener() {
        val needsSensor = isShakeToSkipEnabled || isFlipToPauseEnabled
        if (needsSensor) {
            accelerometer?.let {
                sensorManager?.unregisterListener(this)
                sensorManager?.registerListener(this, it, SensorManager.SENSOR_DELAY_UI)
            }
        } else {
            sensorManager?.unregisterListener(this)
        }
    }

    override fun onResume() {
        super.onResume()
        if (isShakeToSkipEnabled || isFlipToPauseEnabled) {
            syncSensorListener()
        }
    }

    override fun onPause() {
        super.onPause()
        if (!isFlipToPauseEnabled && !isShakeToSkipEnabled) {
            sensorManager?.unregisterListener(this)
        }
    }

    override fun onDestroy() {
        sensorManager?.unregisterListener(this)
        super.onDestroy()
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null || event.sensor.type != Sensor.TYPE_ACCELEROMETER) return

        val x = event.values[0]
        val y = event.values[1]
        val z = event.values[2]

        val now = System.currentTimeMillis()

        // 1. Shake Detection
        if (isShakeToSkipEnabled) {
            val gForce = sqrt((x * x + y * y + z * z).toDouble()) - SensorManager.GRAVITY_EARTH
            if (gForce > 12.0 && now - lastShakeTime > 1000L) {
                lastShakeTime = now
                runOnUiThread {
                    gestureChannel?.invokeMethod("onShakeDetected", null)
                }
            }
        }

        // 2. Flip to Pause / Resume Detection
        if (isFlipToPauseEnabled) {
            if (z < -8.2f && !isFlippedDown) {
                isFlippedDown = true
                runOnUiThread {
                    gestureChannel?.invokeMethod("onFlipDown", null)
                }
            } else if (z > 6.0f && isFlippedDown) {
                isFlippedDown = false
                runOnUiThread {
                    gestureChannel?.invokeMethod("onFlipUp", null)
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        // No-op
    }
}
