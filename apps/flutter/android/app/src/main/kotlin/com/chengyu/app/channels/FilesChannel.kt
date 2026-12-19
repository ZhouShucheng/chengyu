package com.chengyu.app.channels

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Base64
import com.chengyu.app.storage.PathPolicy
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * `chengyu/files`：写入系统「下载」、系统文件选择器、Download 内文件夹选择。
 * 需要 Activity 结果的回调由 [onActivityResult] / [onRequestPermissionsResult] 转发进来。
 */
class FilesChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPickFiles: MethodChannel.Result? = null
    private var pendingFolder: MethodChannel.Result? = null
    private val pendingStorageResults = ArrayList<MethodChannel.Result>()
    private val pendingSharedUris = ArrayList<Uri>()

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        channel = null
        executor.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            METHOD_PUBLIC_DOWNLOADS_DIR -> result.success(publicDownloadsDir())
            METHOD_REQUEST_PUBLIC_DOWNLOADS_ACCESS -> ensureLegacyStorageAccess(result)
            METHOD_PICK_DOWNLOAD_FOLDER -> pickDownloadFolder(result)
            METHOD_SAVE_TO_DOWNLOADS -> saveToDownloads(call, result)
            METHOD_SAVE_TO_DOWNLOADS_DETAILED -> saveToDownloadsDetailed(call, result)
            METHOD_SAVE_FOLDER_TO_DOWNLOADS -> saveFolderToDownloads(call, result)
            METHOD_SAVE_FOLDER_TO_DOWNLOADS_DETAILED ->
                saveFolderToDownloadsDetailed(call, result)
            METHOD_READ_MEDIA_BYTES -> readMediaBytes(call, result)
            METHOD_PICK_FILE -> pickFile(result)
            METHOD_PICK_FILES -> pickFiles(result)
            METHOD_TAKE_SHARED_FILES -> takeSharedFiles(result)
            else -> result.notImplemented()
        }
    }

    private fun publicDownloadsDir(): String =
        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS).absolutePath

    private fun canonicalPublicDownloadsDir(): String =
        File(publicDownloadsDir()).canonicalPath

    private fun canonicalPrivateRoots(): List<String> = listOf(
        activity.filesDir.canonicalPath,
        activity.cacheDir.canonicalPath,
    )

    private fun ensureLegacyStorageAccess(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT != Build.VERSION_CODES.Q ||
            activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        pendingStorageResults.add(result)
        if (pendingStorageResults.size > 1) return
        activity.requestPermissions(
            arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
            REQUEST_LEGACY_STORAGE,
        )
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_LEGACY_STORAGE) return false
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val results = pendingStorageResults.toList()
        pendingStorageResults.clear()
        for (result in results) result.success(granted)
        return true
    }

    private fun pickDownloadFolder(result: MethodChannel.Result) {
        if (pendingFolder != null) {
            result.error("BUSY", "已经有文件夹选择窗口", null)
            return
        }
        pendingFolder = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        }
        try {
            activity.startActivityForResult(intent, REQUEST_PICK_FOLDER)
        } catch (error: Exception) {
            pendingFolder = null
            result.error("PICK_FAILED", error.message ?: "无法打开文件夹选择器", null)
        }
    }

    private fun saveToDownloads(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>(ARG_PATH)
        val fileName = call.argument<String>(ARG_FILE_NAME)
        val folder = try {
            PathPolicy.normalizeRelativeFolder(call.argument<String>(ARG_FOLDER))
        } catch (error: Exception) {
            result.error("BAD_ARGS", error.message ?: "非法下载目录", null)
            return
        }
        if (path.isNullOrBlank() || fileName.isNullOrBlank()) {
            result.error("BAD_ARGS", "缺少文件路径或文件名", null)
            return
        }
        executor.execute {
            try {
                val saved = saveToDownloads(path, fileName, folder)
                activity.runOnUiThread { result.success(saved) }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("SAVE_FAILED", error.message ?: "保存到下载失败", null)
                }
            }
        }
    }

    private fun saveToDownloadsDetailed(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>(ARG_PATH)
        val fileName = call.argument<String>(ARG_FILE_NAME)
        val folder = try {
            PathPolicy.normalizeRelativeFolder(call.argument<String>(ARG_FOLDER))
        } catch (error: Exception) {
            result.error("BAD_ARGS", error.message ?: "非法下载目录", null)
            return
        }
        if (path.isNullOrBlank() || fileName.isNullOrBlank()) {
            result.error("BAD_ARGS", "缺少文件路径或文件名", null)
            return
        }
        executor.execute {
            try {
                val saved = saveToDownloadsEntry(path, fileName, folder)
                activity.runOnUiThread { result.success(saved) }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("SAVE_FAILED", error.message ?: "保存到下载失败", null)
                }
            }
        }
    }

    private fun saveToDownloads(sourcePath: String, fileName: String, folder: String): String {
        val saved = saveToDownloadsEntry(sourcePath, fileName, folder)
        return saved["displayPath"] as String
    }

    private fun saveToDownloadsEntry(
        sourcePath: String,
        fileName: String,
        folder: String,
    ): Map<String, Any> {
        val relativePath = if (folder.isEmpty()) {
            Environment.DIRECTORY_DOWNLOADS
        } else {
            "${Environment.DIRECTORY_DOWNLOADS}/$folder"
        }
        val entry = insertIntoDownloads(sourcePath, fileName, relativePath)
        val displayPath = if (folder.isEmpty()) {
            "Download/${entry.displayName}"
        } else {
            "Download/$folder/${entry.displayName}"
        }
        return mapOf(
            "displayPath" to displayPath,
            "files" to listOf(
                mapOf("fileName" to entry.displayName, "uri" to entry.uri),
            ),
        )
    }

    private fun insertIntoDownloads(
        sourcePath: String,
        fileName: String,
        relativePath: String,
    ): StoredDownload {
        val source = File(sourcePath)
        if (!source.isFile) throw IllegalStateException("源文件不存在")

        val canonical = source.canonicalPath
        if (!PathPolicy.isAllowedPath(
                canonical,
                canonicalPrivateRoots(),
                canonicalPublicDownloadsDir(),
            )
        ) {
            throw SecurityException("不允许的文件路径")
        }

        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
            put(MediaStore.MediaColumns.MIME_TYPE, PathPolicy.mimeForFileName(fileName))
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val resolver = activity.contentResolver
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("无法创建下载条目")

        try {
            val output = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("无法打开输出流")
            output.use { out ->
                source.inputStream().use { input -> input.copyTo(out, 64 * 1024) }
            }
            val done = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            resolver.update(uri, done, null, null)
            val displayName = resolver
                .query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                }
                ?: fileName
            return StoredDownload(displayName, uri.toString())
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }

    private fun saveFolderToDownloads(call: MethodCall, result: MethodChannel.Result) {
        handleFolderSave(call, result, detailed = false)
    }

    private fun saveFolderToDownloadsDetailed(call: MethodCall, result: MethodChannel.Result) {
        handleFolderSave(call, result, detailed = true)
    }

    private fun handleFolderSave(
        call: MethodCall,
        result: MethodChannel.Result,
        detailed: Boolean,
    ) {
        val folder = try {
            PathPolicy.normalizeRelativeFolder(call.argument<String>(ARG_FOLDER))
        } catch (error: Exception) {
            result.error("BAD_ARGS", error.message ?: "非法下载目录", null)
            return
        }
        val folderName = PathPolicy.normalizeDownloadFolderName(
            call.argument<String>(ARG_FOLDER_NAME),
        )
        if (folderName == null) {
            result.error("BAD_ARGS", "非法文件夹名", null)
            return
        }
        val rawFiles = call.argument<List<*>>(ARG_FILES)
        if (rawFiles.isNullOrEmpty()) {
            result.error("BAD_ARGS", "缺少要保存的文件", null)
            return
        }
        val files = ArrayList<Pair<String, String>>(rawFiles.size)
        for (raw in rawFiles) {
            val map = raw as? Map<*, *>
            val path = (map?.get(ARG_PATH) as? String)?.trim()
            val fileName = (map?.get(ARG_FILE_NAME) as? String)?.trim()
            if (path.isNullOrEmpty() || fileName.isNullOrEmpty()) {
                result.error("BAD_ARGS", "文件参数不合法", null)
                return
            }
            files.add(path to fileName)
        }
        executor.execute {
            try {
                val (displayPath, savedFiles) =
                    saveFolderToDownloads(folder, folderName, files)
                val payload: Any = if (detailed) {
                    mapOf(
                        "displayPath" to displayPath,
                        "files" to savedFiles.map {
                            mapOf("fileName" to it.displayName, "uri" to it.uri)
                        },
                    )
                } else {
                    displayPath
                }
                activity.runOnUiThread { result.success(payload) }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("SAVE_FAILED", error.message ?: "保存到下载文件夹失败", null)
                }
            }
        }
    }

    private fun saveFolderToDownloads(
        folder: String,
        folderName: String,
        files: List<Pair<String, String>>,
    ): Pair<String, List<StoredDownload>> {
        val privateRoots = canonicalPrivateRoots()
        val publicDownloads = canonicalPublicDownloadsDir()
        for ((path, _) in files) {
            val source = File(path)
            if (!source.isFile) throw IllegalStateException("源文件不存在")
            if (!PathPolicy.isAllowedPath(source.canonicalPath, privateRoots, publicDownloads)) {
                throw SecurityException("不允许的文件路径")
            }
        }
        val root = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        var chosen: String? = null
        for (index in 0 until 1000) {
            val candidate = if (index == 0) folderName else "$folderName ($index)"
            val dir = when {
                folder.isEmpty() -> File(root, candidate)
                else -> File(File(root, folder), candidate)
            }
            val exists = try {
                dir.exists()
            } catch (_: Exception) {
                false
            }
            if (!exists) {
                chosen = candidate
                break
            }
        }
        if (chosen == null) throw IllegalStateException("同名文件夹过多")
        val relativePath = if (folder.isEmpty()) {
            "${Environment.DIRECTORY_DOWNLOADS}/$chosen"
        } else {
            "${Environment.DIRECTORY_DOWNLOADS}/$folder/$chosen"
        }
        val resolver = activity.contentResolver
        val inserted = ArrayList<StoredDownload>(files.size)
        try {
            for ((path, fileName) in files) {
                inserted.add(insertIntoDownloads(path, fileName, relativePath))
            }
        } catch (error: Exception) {
            for (entry in inserted) {
                try {
                    resolver.delete(Uri.parse(entry.uri), null, null)
                } catch (_: Exception) {
                    // 回滚失败不影响错误返回
                }
            }
            throw error
        }
        val displayPath = if (folder.isEmpty()) "Download/$chosen" else "Download/$folder/$chosen"
        return displayPath to inserted
    }

    private fun readMediaBytes(call: MethodCall, result: MethodChannel.Result) {
        val raw = call.argument<String>(ARG_URI)
        val uri = raw?.let { Uri.parse(it) }
        if (uri == null || uri.scheme != "content" || uri.authority != MediaStore.AUTHORITY) {
            result.error("BAD_ARGS", "非法文件位置", null)
            return
        }
        executor.execute {
            try {
                val bytes = readUri(uri, MAX_MEDIA_BYTES, "图片文件过大")
                activity.runOnUiThread { result.success(bytes) }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("READ_FAILED", error.message ?: "无法读取文件", null)
                }
            }
        }
    }

    private fun pickFile(result: MethodChannel.Result) {
        if (pendingPick != null || pendingPickFiles != null) {
            result.error("BUSY", "已经有文件选择窗口", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        try {
            activity.startActivityForResult(intent, REQUEST_PICK_FILE)
        } catch (error: Exception) {
            pendingPick = null
            result.error("PICK_FAILED", error.message ?: "无法打开文件选择器", null)
        }
    }

    private fun pickFiles(result: MethodChannel.Result) {
        if (pendingPick != null || pendingPickFiles != null) {
            result.error("BUSY", "已经有文件选择窗口", null)
            return
        }
        pendingPickFiles = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        try {
            activity.startActivityForResult(intent, REQUEST_PICK_FILES)
        } catch (error: Exception) {
            pendingPickFiles = null
            result.error("PICK_FAILED", error.message ?: "无法打开文件选择器", null)
        }
    }

    fun acceptShareIntent(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        for (uri in extractSharedUris(intent)) {
            if (uri.scheme == "content") pendingSharedUris.add(uri)
        }
    }

    @Suppress("DEPRECATION")
    private fun extractSharedUris(intent: Intent): List<Uri> {
        val uris = LinkedHashSet<Uri>()
        val clip = intent.clipData
        if (clip != null) {
            for (index in 0 until clip.itemCount) {
                clip.getItemAt(index).uri?.let { uris.add(it) }
            }
        }
        if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
            val list = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
            if (list != null) uris.addAll(list.filterNotNull())
        } else {
            val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            if (uri != null) uris.add(uri)
        }
        return uris.toList()
    }

    private fun takeSharedFiles(result: MethodChannel.Result) {
        if (pendingSharedUris.isEmpty()) {
            result.success(emptyList<Map<String, Any>>())
            return
        }
        val uris = pendingSharedUris.toList()
        pendingSharedUris.clear()
        if (uris.size > MAX_BATCH_FILES) {
            result.error("TOO_MANY_FILES", "一次最多导入 $MAX_BATCH_FILES 个文件", null)
            return
        }
        executor.execute {
            val payload = readFileEntries(uris)
            activity.runOnUiThread { result.success(payload) }
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        when (requestCode) {
            REQUEST_PICK_FOLDER -> {
                handlePickFolderResult(resultCode, data)
                return true
            }
            REQUEST_PICK_FILE -> {
                handlePickFileResult(resultCode, data)
                return true
            }
            REQUEST_PICK_FILES -> {
                handlePickFilesResult(resultCode, data)
                return true
            }
            else -> return false
        }
    }

    private fun handlePickFolderResult(resultCode: Int, data: Intent?) {
        val result = pendingFolder
        pendingFolder = null
        if (result == null) return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        val folder = try {
            resolveDownloadFolder(uri)
        } catch (_: Exception) {
            null
        }
        if (folder == null) {
            result.error("UNSUPPORTED_DIR", "只能选择 Download 文件夹内的位置", null)
            return
        }
        try {
            activity.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: Exception) {
            // 系统不要求或不允许持久授权时忽略；实际写入走公共 Download 路径
        }
        result.success(folder)
    }

    private fun resolveDownloadFolder(uri: Uri): String? = PathPolicy.resolveDownloadFolder(
        authority = uri.authority,
        treeDocumentId = DocumentsContract.getTreeDocumentId(uri),
        primaryRoot = Environment.getExternalStorageDirectory().canonicalPath,
        publicDownloadsDir = canonicalPublicDownloadsDir(),
    )

    private fun handlePickFileResult(resultCode: Int, data: Intent?) {
        val result = pendingPick
        pendingPick = null
        if (result == null) return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        executor.execute {
            try {
                val bytes = readUri(uri)
                activity.runOnUiThread {
                    result.success(Base64.encodeToString(bytes, Base64.NO_WRAP))
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    result.error("PICK_FAILED", error.message ?: "读取文件失败", null)
                }
            }
        }
    }

    private fun extractSelectedUris(data: Intent?): List<Uri> {
        if (data == null) return emptyList()
        val uris = LinkedHashSet<Uri>()
        val clip = data.clipData
        if (clip != null) {
            for (index in 0 until clip.itemCount) {
                clip.getItemAt(index).uri?.let { uris.add(it) }
            }
        }
        if (uris.isEmpty()) data.data?.let { uris.add(it) }
        return uris.toList()
    }

    private fun handlePickFilesResult(resultCode: Int, data: Intent?) {
        val result = pendingPickFiles
        pendingPickFiles = null
        if (result == null) return
        val uris = extractSelectedUris(data)
        if (resultCode != Activity.RESULT_OK || uris.isEmpty()) {
            result.success(emptyList<Map<String, Any>>())
            return
        }
        if (uris.size > MAX_BATCH_FILES) {
            result.error("TOO_MANY_FILES", "一次最多选择 $MAX_BATCH_FILES 个文件", null)
            return
        }
        executor.execute {
            val payload = readFileEntries(uris)
            activity.runOnUiThread { result.success(payload) }
        }
    }

    private fun readFileEntries(uris: List<Uri>): List<Map<String, Any>> {
        val entries = ArrayList<Map<String, Any>>(uris.size)
        var totalBytes = 0
        for (uri in uris) {
            val name = displayName(uri)
            val remaining = MAX_BATCH_BYTES - totalBytes
            if (remaining <= 0) {
                entries.add(errorFileEntry(name, "批量文件合计超过 $MAX_BATCH_MB MB"))
                continue
            }
            val limit = minOf(MAX_BATCH_BYTES, remaining)
            val tooLarge = if (remaining < MAX_BATCH_BYTES) {
                "批量文件合计超过 $MAX_BATCH_MB MB"
            } else {
                "文件超过 $MAX_BATCH_MB MB"
            }
            try {
                val bytes = readUri(uri, limit, tooLarge)
                totalBytes += bytes.size
                entries.add(
                    mapOf(
                        "name" to name,
                        "data" to Base64.encodeToString(bytes, Base64.NO_WRAP),
                    ),
                )
            } catch (error: Exception) {
                entries.add(errorFileEntry(name, error.message ?: "读取文件失败"))
            }
        }
        return entries
    }

    private fun errorFileEntry(name: String, message: String): Map<String, Any> =
        mapOf("name" to name, "error" to message)

    private fun displayName(uri: Uri): String {
        val queried = try {
            activity.contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Exception) {
            null
        }
        val raw = queried?.trim()?.takeIf { it.isNotEmpty() }
            ?: uri.lastPathSegment?.substringAfterLast('/')?.takeIf { it.isNotEmpty() }
            ?: "书签文件"
        return raw.take(120)
    }

    private fun readUri(
        uri: Uri,
        maxBytes: Int = MAX_PICK_BYTES,
        tooLargeMessage: String = "文件超过 $MAX_PICK_MB MB",
    ): ByteArray {
        val input = activity.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("无法打开文件")
        input.use { stream ->
            val buffer = ByteArrayOutputStream()
            val chunk = ByteArray(64 * 1024)
            var total = 0
            while (true) {
                val read = stream.read(chunk)
                if (read < 0) break
                total += read
                if (total > maxBytes) {
                    throw IllegalStateException(tooLargeMessage)
                }
                buffer.write(chunk, 0, read)
            }
            return buffer.toByteArray()
        }
    }

    companion object {
        const val CHANNEL = "chengyu/files"

        const val METHOD_PUBLIC_DOWNLOADS_DIR = "publicDownloadsDir"
        const val METHOD_REQUEST_PUBLIC_DOWNLOADS_ACCESS = "requestPublicDownloadsAccess"
        const val METHOD_PICK_DOWNLOAD_FOLDER = "pickDownloadFolder"
        const val METHOD_SAVE_TO_DOWNLOADS = "saveToDownloads"
        const val METHOD_SAVE_TO_DOWNLOADS_DETAILED = "saveToDownloadsDetailed"
        const val METHOD_SAVE_FOLDER_TO_DOWNLOADS = "saveFolderToDownloads"
        const val METHOD_SAVE_FOLDER_TO_DOWNLOADS_DETAILED =
            "saveFolderToDownloadsDetailed"
        const val METHOD_READ_MEDIA_BYTES = "readMediaBytes"
        const val METHOD_PICK_FILE = "pickFile"
        const val METHOD_PICK_FILES = "pickFiles"
        const val METHOD_TAKE_SHARED_FILES = "takeSharedFiles"

        const val ARG_PATH = "path"
        const val ARG_FILE_NAME = "fileName"
        const val ARG_FOLDER = "folder"
        const val ARG_FOLDER_NAME = "folderName"
        const val ARG_FILES = "files"
        const val ARG_URI = "uri"

        private const val REQUEST_PICK_FILE = 401
        private const val REQUEST_LEGACY_STORAGE = 402
        private const val REQUEST_PICK_FOLDER = 403
        private const val REQUEST_PICK_FILES = 404
        private const val MAX_PICK_MB = 32
        private const val MAX_PICK_BYTES = MAX_PICK_MB * 1024 * 1024
        private const val MAX_BATCH_FILES = 20
        private const val MAX_BATCH_MB = 16
        private const val MAX_BATCH_BYTES = MAX_BATCH_MB * 1024 * 1024
        private const val MAX_MEDIA_MB = 64
        private const val MAX_MEDIA_BYTES = MAX_MEDIA_MB * 1024 * 1024
    }

    private data class StoredDownload(val displayName: String, val uri: String)
}
