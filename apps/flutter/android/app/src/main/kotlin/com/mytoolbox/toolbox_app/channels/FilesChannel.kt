package com.mytoolbox.toolbox_app.channels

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
import android.util.Base64
import com.mytoolbox.toolbox_app.storage.PathPolicy
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * `toolbox/files`：写入系统「下载」、系统文件选择器、Download 内文件夹选择。
 * 需要 Activity 结果的回调由 [onActivityResult] / [onRequestPermissionsResult] 转发进来。
 */
class FilesChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var pendingPick: MethodChannel.Result? = null
    private var pendingFolder: MethodChannel.Result? = null
    private val pendingStorageResults = ArrayList<MethodChannel.Result>()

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
            METHOD_SAVE_FOLDER_TO_DOWNLOADS -> saveFolderToDownloads(call, result)
            METHOD_PICK_FILE -> pickFile(result)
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

    private fun saveToDownloads(sourcePath: String, fileName: String, folder: String): String {
        val relativePath = if (folder.isEmpty()) {
            Environment.DIRECTORY_DOWNLOADS
        } else {
            "${Environment.DIRECTORY_DOWNLOADS}/$folder"
        }
        val displayName = insertIntoDownloads(sourcePath, fileName, relativePath, ArrayList())
        return if (folder.isEmpty()) {
            "Download/$displayName"
        } else {
            "Download/$folder/$displayName"
        }
    }

    private fun insertIntoDownloads(
        sourcePath: String,
        fileName: String,
        relativePath: String,
        insertedUris: MutableList<Uri>,
    ): String {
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
            insertedUris.add(uri)
            return resolver
                .query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                }
                ?: fileName
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }

    private fun saveFolderToDownloads(call: MethodCall, result: MethodChannel.Result) {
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
                val saved = saveFolderToDownloads(folder, folderName, files)
                activity.runOnUiThread { result.success(saved) }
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
    ): String {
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
        val inserted = ArrayList<Uri>(files.size)
        try {
            for ((path, fileName) in files) {
                insertIntoDownloads(path, fileName, relativePath, inserted)
            }
        } catch (error: Exception) {
            for (uri in inserted) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Exception) {
                    // 回滚失败不影响错误返回
                }
            }
            throw error
        }
        return if (folder.isEmpty()) "Download/$chosen" else "Download/$folder/$chosen"
    }

    private fun pickFile(result: MethodChannel.Result) {
        if (pendingPick != null) {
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

    private fun readUri(uri: Uri): ByteArray {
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
                if (total > MAX_PICK_BYTES) {
                    throw IllegalStateException("文件超过 32 MB")
                }
                buffer.write(chunk, 0, read)
            }
            return buffer.toByteArray()
        }
    }

    companion object {
        const val CHANNEL = "toolbox/files"

        const val METHOD_PUBLIC_DOWNLOADS_DIR = "publicDownloadsDir"
        const val METHOD_REQUEST_PUBLIC_DOWNLOADS_ACCESS = "requestPublicDownloadsAccess"
        const val METHOD_PICK_DOWNLOAD_FOLDER = "pickDownloadFolder"
        const val METHOD_SAVE_TO_DOWNLOADS = "saveToDownloads"
        const val METHOD_SAVE_FOLDER_TO_DOWNLOADS = "saveFolderToDownloads"
        const val METHOD_PICK_FILE = "pickFile"

        const val ARG_PATH = "path"
        const val ARG_FILE_NAME = "fileName"
        const val ARG_FOLDER = "folder"
        const val ARG_FOLDER_NAME = "folderName"
        const val ARG_FILES = "files"

        private const val REQUEST_PICK_FILE = 401
        private const val REQUEST_LEGACY_STORAGE = 402
        private const val REQUEST_PICK_FOLDER = 403
        private const val MAX_PICK_BYTES = 32 * 1024 * 1024
    }
}
