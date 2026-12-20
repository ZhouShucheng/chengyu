package com.chengyu.app.channels

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Locale
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * `chengyu/music_library`：读取本机音频与扫描指定文件夹。
 *
 * - 全部音乐：通过 MediaStore 读取系统音频（不做过滤）。
 * - 指定文件夹：通过 SAF 目录树递归扫描音频文件，持久保留只读授权。
 * - 只读：不修改、不删除任何文件；封面临时读取内嵌图片并压缩返回。
 */
class MusicLibraryChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingFolder: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        channel = null
        pendingPermission = null
        pendingFolder = null
        executor.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            METHOD_STATUS -> result.success(permissionState())
            METHOD_REQUEST_PERMISSION -> requestPermission(result)
            METHOD_OPEN_SETTINGS -> openSettings(result)
            METHOD_LIST_ALL_MUSIC -> listAllMusic(result)
            METHOD_LIST_MUSIC_IN_FOLDERS -> {
                val uris = call.argument<List<String>>("uris") ?: emptyList()
                listMusicInFolders(uris, result)
            }
            METHOD_PICK_FOLDER -> pickFolder(result)
            METHOD_RELEASE_FOLDER -> {
                val rawUri = call.argument<String>("uri")
                releaseFolder(rawUri, result)
            }
            METHOD_LOAD_ARTWORK -> {
                val rawUri = call.argument<String>("uri")
                loadArtwork(rawUri, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun hasPermission(permission: String): Boolean =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun audioPermission(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    private fun permissionState(): String =
        if (hasPermission(audioPermission())) "granted" else "denied"

    private fun requestPermission(result: MethodChannel.Result) {
        if (permissionState() == "granted") {
            result.success("granted")
            return
        }
        if (pendingPermission != null) {
            result.error("BUSY", "正在等待权限结果", null)
            return
        }
        pendingPermission = result
        activity.requestPermissions(arrayOf(audioPermission()), REQUEST_MUSIC_PERMISSION)
    }

    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST_MUSIC_PERMISSION) return false
        val result = pendingPermission
        pendingPermission = null
        result?.success(permissionState())
        return true
    }

    private fun openSettings(result: MethodChannel.Result) {
        try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:${activity.packageName}"),
            )
            activity.startActivity(intent)
            result.success(null)
        } catch (error: Exception) {
            result.error("SETTINGS_FAILED", error.message ?: "无法打开设置", null)
        }
    }

    private fun cleanValue(raw: String?): String {
        val value = raw?.trim() ?: ""
        return if (value.isEmpty() || value.equals("<unknown>", ignoreCase = true)) "" else value
    }

    private fun listAllMusic(result: MethodChannel.Result) {
        if (permissionState() == "denied") {
            result.success(emptyList<Map<String, Any>>())
            return
        }
        executor.execute {
            val items = ArrayList<Map<String, Any>>()
            try {
                val collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                val projection = arrayOf(
                    MediaStore.Audio.Media._ID,
                    MediaStore.Audio.Media.TITLE,
                    MediaStore.Audio.Media.ARTIST,
                    MediaStore.Audio.Media.ALBUM,
                    MediaStore.Audio.Media.DURATION,
                    MediaStore.Audio.Media.DATE_MODIFIED,
                    MediaStore.Audio.Media.DISPLAY_NAME,
                    MediaStore.Audio.Media.RELATIVE_PATH,
                    MediaStore.MediaColumns.VOLUME_NAME,
                    MediaStore.MediaColumns.SIZE,
                )
                activity.contentResolver.query(
                    collection,
                    projection,
                    null,
                    null,
                    "${MediaStore.Audio.Media.DATE_MODIFIED} DESC",
                )?.use { cursor ->
                    val idIndex = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                    val titleIndex = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                    val artistIndex = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                    val albumIndex = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
                    val durationIndex = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
                    val modifiedIndex = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
                    val nameIndex = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
                    val folderIndex = cursor.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
                    val volumeIndex = cursor.getColumnIndex(MediaStore.MediaColumns.VOLUME_NAME)
                    val sizeIndex = cursor.getColumnIndex(MediaStore.MediaColumns.SIZE)
                    while (cursor.moveToNext()) {
                        val id = cursor.getLong(idIndex)
                        val uri = ContentUris.withAppendedId(collection, id).toString()
                        val fileName = cleanValue(cursor.getString(nameIndex))
                        val title = cleanValue(cursor.getString(titleIndex)).ifEmpty {
                            fileName.substringBeforeLast('.', fileName).ifEmpty { "未命名音频" }
                        }
                        val artist = cleanValue(cursor.getString(artistIndex))
                        val album = cleanValue(cursor.getString(albumIndex))
                        val durationMs = cursor.getLong(durationIndex).coerceAtLeast(0)
                        val modifiedAt = cursor.getLong(modifiedIndex).coerceAtLeast(0)
                        val folderRaw = if (folderIndex >= 0) cursor.getString(folderIndex) ?: "" else ""
                        val folder = folderRaw.trim().trim('/')
                        val volume = if (volumeIndex >= 0) cursor.getString(volumeIndex) ?: "" else ""
                        val displayName = fileName.ifEmpty { "audio_$id" }
                        val filePath = mediaFilePath(volume, folder, displayName)
                        val sizeBytes = if (sizeIndex >= 0) cursor.getLong(sizeIndex) else 0L
                        items.add(
                            mapOf(
                                "id" to id.toString(),
                                "uri" to uri,
                                "title" to title,
                                "artist" to artist,
                                "album" to album,
                                "durationMs" to durationMs,
                                "modifiedAt" to modifiedAt,
                                "folder" to folder,
                                "filePath" to (filePath ?: ""),
                                "sizeBytes" to sizeBytes,
                            ),
                        )
                    }
                }
            } catch (_: Exception) {
                // 权限被回收或媒体库查询失败时返回空列表，由页面显示空态 / 权限态
            }
            activity.runOnUiThread { result.success(items) }
        }
    }

    private fun primaryStorageRoot(): String {
        @Suppress("DEPRECATION")
        val root = Environment.getExternalStorageDirectory().absolutePath
        return root
    }

    private fun mediaFilePath(volume: String, folder: String, displayName: String): String? {
        val root = when {
            volume.isEmpty() ||
                volume == MediaStore.VOLUME_EXTERNAL_PRIMARY ||
                volume == "external_primary" ||
                volume == "external" -> primaryStorageRoot()
            else -> "/storage/$volume"
        }
        val relative = if (folder.isEmpty()) displayName else "$folder/$displayName"
        return "$root/$relative"
    }

    private fun listMusicInFolders(treeUris: List<String>, result: MethodChannel.Result) {
        if (treeUris.isEmpty()) {
            result.success(emptyList<Map<String, Any>>())
            return
        }
        executor.execute {
            val items = ArrayList<Map<String, Any>>()
            try {
                for (rawTree in treeUris) {
                    val treeUri = Uri.parse(rawTree)
                    val rootDocId = try {
                        DocumentsContract.getTreeDocumentId(treeUri)
                    } catch (_: Exception) {
                        continue
                    }
                    val rootName = rootDisplayName(treeUri, rootDocId)
                    val visited = HashSet<String>()
                    walkFolder(treeUri, rootDocId, rootName, "", visited, items)
                }
            } catch (_: Exception) {
                // 授权失效或目录不可读时跳过对应文件夹
            }
            activity.runOnUiThread { result.success(items) }
        }
    }

    private fun rootDisplayName(treeUri: Uri, rootDocId: String): String {
        val rootUri = try {
            DocumentsContract.buildDocumentUriUsingTree(treeUri, rootDocId)
        } catch (_: Exception) {
            null
        }
        if (rootUri != null) {
            try {
                activity.contentResolver.query(
                    rootUri,
                    arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val name = cleanValue(cursor.getString(0))
                        if (name.isNotEmpty()) return name
                    }
                }
            } catch (_: Exception) {
                // 查询不到显示名时使用路径后缀
            }
        }
        val suffix = rootDocId.substringAfter(':', "").trim('/')
        val name = suffix.substringAfterLast('/').trim()
        return name.ifEmpty { "内部存储" }
    }

    private fun walkFolder(
        treeUri: Uri,
        docId: String,
        rootName: String,
        relativePath: String,
        visited: MutableSet<String>,
        items: MutableList<Map<String, Any>>,
    ) {
        if (!visited.add(docId)) return
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        )
        try {
            activity.contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                val idIndex = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                val nameIndex = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                val mimeIndex = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_MIME_TYPE)
                val sizeIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
                val modifiedIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)
                while (cursor.moveToNext()) {
                    val childId = cursor.getString(idIndex) ?: continue
                    val name = cursor.getString(nameIndex) ?: continue
                    if (name.startsWith(".")) continue
                    val mime = cursor.getString(mimeIndex) ?: ""
                    if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                        val nextRelative = if (relativePath.isEmpty()) name else "$relativePath/$name"
                        walkFolder(treeUri, childId, rootName, nextRelative, visited, items)
                        continue
                    }
                    if (!isAudioName(name)) continue
                    val documentUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, childId)
                    val folder = if (relativePath.isEmpty()) rootName else "$rootName/$relativePath"
                    val sizeBytes = if (sizeIndex >= 0) cursor.getLong(sizeIndex) else 0L
                    val modifiedAt = if (modifiedIndex >= 0) cursor.getLong(modifiedIndex) else 0L
                    items.add(readFolderMusic(documentUri, childId, name, folder, sizeBytes, modifiedAt))
                }
            }
        } catch (_: Exception) {
            // 单个目录读取失败不影响其他目录
        }
    }

    private fun readFolderMusic(
        documentUri: Uri,
        docId: String,
        fileName: String,
        folder: String,
        sizeBytes: Long,
        modifiedAt: Long,
    ): Map<String, Any> {
        var title = fileName.substringBeforeLast('.', fileName).ifEmpty { "未命名音频" }
        var artist = ""
        var album = ""
        var durationMs = 0L
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(activity, documentUri)
            val metaTitle = cleanValue(retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE))
            if (metaTitle.isNotEmpty()) title = metaTitle
            val metaArtist = cleanValue(retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST))
            val metaAlbumArtist = cleanValue(
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST),
            )
            artist = metaArtist.ifEmpty { metaAlbumArtist }
            album = cleanValue(retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM))
            durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()?.coerceAtLeast(0) ?: 0L
        } catch (_: Exception) {
            // 元数据读取失败时回退文件名
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // 忽略释放失败
            }
        }
        return mapOf(
            "id" to documentUri.toString(),
            "uri" to documentUri.toString(),
            "title" to title,
            "artist" to artist,
            "album" to album,
            "durationMs" to durationMs,
            "modifiedAt" to modifiedAt,
            "folder" to folder,
            "filePath" to (documentFilePath(docId) ?: ""),
            "sizeBytes" to sizeBytes,
        )
    }

    private fun isAudioName(name: String): Boolean {
        val dot = name.lastIndexOf('.')
        if (dot <= 0 || dot == name.length - 1) return false
        val ext = name.substring(dot + 1).lowercase(Locale.ROOT)
        return ext in AUDIO_EXTENSIONS
    }

    private fun documentFilePath(docId: String): String? {
        val colon = docId.indexOf(':')
        if (colon <= 0) return null
        val volume = docId.substring(0, colon)
        val relative = docId.substring(colon + 1).trimStart('/')
        if (relative.isEmpty()) return null
        val root = if (volume == "primary") primaryStorageRoot() else "/storage/$volume"
        return "$root/$relative"
    }

    private fun pickFolder(result: MethodChannel.Result) {
        if (pendingFolder != null) {
            result.error("BUSY", "已经有文件夹选择窗口", null)
            return
        }
        pendingFolder = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        }
        try {
            activity.startActivityForResult(intent, REQUEST_PICK_MUSIC_FOLDER)
        } catch (error: Exception) {
            pendingFolder = null
            result.error("PICK_FAILED", error.message ?: "无法打开文件夹选择器", null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK_MUSIC_FOLDER) return false
        val result = pendingFolder
        pendingFolder = null
        if (result == null) return true
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        try {
            activity.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (_: Exception) {
            // 某些提供方不支持持久授权时仍可临时读取
        }
        val name = try {
            val rootDocId = DocumentsContract.getTreeDocumentId(uri)
            rootDisplayName(uri, rootDocId)
        } catch (_: Exception) {
            "文件夹"
        }
        result.success(mapOf("uri" to uri.toString(), "name" to name))
        return true
    }

    private fun releaseFolder(rawUri: String?, result: MethodChannel.Result) {
        if (rawUri.isNullOrBlank()) {
            result.success(null)
            return
        }
        try {
            activity.contentResolver.releasePersistableUriPermission(
                Uri.parse(rawUri),
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (_: Exception) {
            // 授权已失效时忽略
        }
        result.success(null)
    }

    private fun loadArtwork(rawUri: String?, result: MethodChannel.Result) {
        if (rawUri.isNullOrBlank()) {
            result.success(null)
            return
        }
        executor.execute {
            val bytes = try {
                val uri = Uri.parse(rawUri)
                val retriever = MediaMetadataRetriever()
                var embedded: ByteArray? = null
                try {
                    retriever.setDataSource(activity, uri)
                    embedded = retriever.embeddedPicture
                } finally {
                    try {
                        retriever.release()
                    } catch (_: Exception) {
                        // 忽略
                    }
                }
                if (embedded == null || embedded.isEmpty()) {
                    null
                } else {
                    compressArtwork(embedded)
                }
            } catch (_: Exception) {
                null
            }
            activity.runOnUiThread { result.success(bytes) }
        }
    }

    private fun compressArtwork(raw: ByteArray): ByteArray? {
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(raw, 0, raw.size, bounds)
            var sample = 1
            while (bounds.outWidth / sample > MAX_ARTWORK_SIZE ||
                bounds.outHeight / sample > MAX_ARTWORK_SIZE
            ) {
                sample *= 2
            }
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            val bitmap = BitmapFactory.decodeByteArray(raw, 0, raw.size, opts) ?: return null
            val output = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 84, output)
            bitmap.recycle()
            output.toByteArray()
        } catch (_: Exception) {
            null
        }
    }

    companion object {
        const val CHANNEL = "chengyu/music_library"
        const val METHOD_STATUS = "status"
        const val METHOD_REQUEST_PERMISSION = "requestPermission"
        const val METHOD_OPEN_SETTINGS = "openSettings"
        const val METHOD_LIST_ALL_MUSIC = "listAllMusic"
        const val METHOD_LIST_MUSIC_IN_FOLDERS = "listMusicInFolders"
        const val METHOD_PICK_FOLDER = "pickFolder"
        const val METHOD_RELEASE_FOLDER = "releaseFolder"
        const val METHOD_LOAD_ARTWORK = "loadArtwork"
        private const val REQUEST_MUSIC_PERMISSION = 502
        private const val REQUEST_PICK_MUSIC_FOLDER = 503
        private const val MAX_ARTWORK_SIZE = 512
        private val AUDIO_EXTENSIONS = setOf(
            "mp3",
            "m4a",
            "m4b",
            "aac",
            "flac",
            "wav",
            "wave",
            "ogg",
            "oga",
            "opus",
            "wma",
            "ape",
            "aiff",
            "aif",
            "alac",
        )
    }
}
