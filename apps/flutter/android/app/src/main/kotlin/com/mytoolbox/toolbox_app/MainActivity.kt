package com.mytoolbox.toolbox_app

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Locale
import java.util.concurrent.Executors

private const val REQUEST_PICK_FILE = 401
private const val REQUEST_LEGACY_STORAGE = 402
private const val REQUEST_PICK_FOLDER = 403
private const val MAX_PICK_BYTES = 32 * 1024 * 1024
private const val TASK_WORK_PREFIX = ".tbx-"

/**
 * 原生文件 / 多媒体能力：
 * - `toolbox/files`：写入系统「下载」、系统文件选择器
 * - `toolbox/ffmpeg`：执行 nativeLibraryDir 里的 ffmpeg（合流 / 抽轨）
 * - `toolbox/notify`：下载通知与前台服务
 * - `toolbox/vault`：Android Keystore 加密保存平台凭据
 *
 * 所有耗时操作都在单线程池里，结果回到主线程再回给 Dart。
 */
class MainActivity : FlutterActivity() {
    private val filesExecutor = Executors.newSingleThreadExecutor()
    private val ffmpegExecutor = Executors.newSingleThreadExecutor()
    private val vaultExecutor = Executors.newSingleThreadExecutor()
    private var pendingPick: MethodChannel.Result? = null
    private var pendingFolder: MethodChannel.Result? = null
    private val pendingStorageResults = ArrayList<MethodChannel.Result>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestNotificationPermission()
    }

    private fun publicDownloadsDir(): String =
        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS).absolutePath

    /** 公共 Download 下隐藏的任务工作目录：`<Download>/<folder>/.tbx-<taskId>/...`。 */
    private fun isPublicTaskWork(canonical: String): Boolean {
        val root = File(publicDownloadsDir()).canonicalPath
        if (!canonical.startsWith("$root${File.separator}")) return false
        val relative = canonical.substring(root.length + 1)
        return relative.split(File.separatorChar).any { it.startsWith(TASK_WORK_PREFIX) }
    }

    private fun isAllowedPath(canonical: String): Boolean {
        val roots = listOf(filesDir.canonicalPath, cacheDir.canonicalPath)
        if (roots.any { canonical == it || canonical.startsWith("$it${File.separator}") }) {
            return true
        }
        return isPublicTaskWork(canonical)
    }

    private fun normalizeRelativeFolder(raw: String?): String {
        if (raw.isNullOrBlank()) return ""
        val parts = raw.replace('\\', '/')
            .split('/')
            .map { it.trim() }
            .filter { it.isNotEmpty() && it != "." }
        if (parts.any { it == ".." }) throw IllegalArgumentException("非法下载目录")
        return parts.joinToString("/")
    }

    private fun resolveDownloadFolder(uri: Uri): String? {
        if (uri.authority != "com.android.externalstorage.documents") return null
        val id = DocumentsContract.getTreeDocumentId(uri) ?: return null
        val sep = id.indexOf(':')
        if (sep < 0) return null
        if (id.substring(0, sep) != "primary") return null
        val relative = id.substring(sep + 1).trim('/')
        val download = File(publicDownloadsDir()).canonicalFile
        val base = Environment.getExternalStorageDirectory().canonicalFile
        val target = if (relative.isEmpty()) base else File(base, relative).canonicalFile
        if (target != download && !target.path.startsWith(download.path + File.separator)) {
            return null
        }
        if (target == download) return ""
        return target.path.substring(download.path.length + 1).replace(File.separatorChar, '/')
    }

    /** 首次开始下载时调用：Android 10 申请旧存储权限；Android 11+ 直写公共 Download 不需要权限。 */
    private fun ensureLegacyStorageAccess(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT != Build.VERSION_CODES.Q ||
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        pendingStorageResults.add(result)
        if (pendingStorageResults.size > 1) return
        requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), REQUEST_LEGACY_STORAGE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_LEGACY_STORAGE) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val results = pendingStorageResults.toList()
        pendingStorageResults.clear()
        for (result in results) result.success(granted)
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "toolbox/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "publicDownloadsDir" -> result.success(publicDownloadsDir())
                "requestPublicDownloadsAccess" -> ensureLegacyStorageAccess(result)
                "pickDownloadFolder" -> {
                    if (pendingFolder != null) {
                        result.error("BUSY", "已经有文件夹选择窗口", null)
                        return@setMethodCallHandler
                    }
                    pendingFolder = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                        )
                    }
                    try {
                        startActivityForResult(intent, REQUEST_PICK_FOLDER)
                    } catch (error: Exception) {
                        pendingFolder = null
                        result.error("PICK_FAILED", error.message ?: "无法打开文件夹选择器", null)
                    }
                }
                "saveToDownloads" -> {
                    val path = call.argument<String>("path")
                    val fileName = call.argument<String>("fileName")
                    val folder = try {
                        normalizeRelativeFolder(call.argument<String>("folder"))
                    } catch (error: Exception) {
                        result.error("BAD_ARGS", error.message ?: "非法下载目录", null)
                        return@setMethodCallHandler
                    }
                    if (path.isNullOrBlank() || fileName.isNullOrBlank()) {
                        result.error("BAD_ARGS", "缺少文件路径或文件名", null)
                        return@setMethodCallHandler
                    }
                    filesExecutor.execute {
                        try {
                            val saved = saveToDownloads(path, fileName, folder)
                            runOnUiThread { result.success(saved) }
                        } catch (error: Exception) {
                            runOnUiThread {
                                result.error(
                                    "SAVE_FAILED",
                                    error.message ?: "保存到下载失败",
                                    null
                                )
                            }
                        }
                    }
                }
                "pickFile" -> {
                    if (pendingPick != null) {
                        result.error("BUSY", "已经有文件选择窗口", null)
                        return@setMethodCallHandler
                    }
                    pendingPick = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    try {
                        startActivityForResult(intent, REQUEST_PICK_FILE)
                    } catch (error: Exception) {
                        pendingPick = null
                        result.error("PICK_FAILED", error.message ?: "无法打开文件选择器", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "toolbox/notify").setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> {
                    requestNotificationPermission()
                    result.success(null)
                }
                "start" -> {
                    val title = call.argument<String>("title") ?: "下载"
                    val text = call.argument<String>("text") ?: "正在下载"
                    val progress = call.argument<Double>("progress") ?: 0.0
                    val color = call.argument<Int>("color")
                    DownloadService.start(this, title, text, progress, color)
                    result.success(null)
                }
                "update" -> {
                    val title = call.argument<String>("title") ?: "下载"
                    val text = call.argument<String>("text") ?: "正在下载"
                    val progress = call.argument<Double>("progress") ?: 0.0
                    val color = call.argument<Int>("color")
                    DownloadNotifierBridge.update(this, title, text, progress, color)
                    result.success(null)
                }
                "finish" -> {
                    val title = call.argument<String>("title") ?: "下载"
                    val text = call.argument<String>("text") ?: "已完成"
                    val ok = call.argument<Boolean>("ok") ?: true
                    val color = call.argument<Int>("color")
                    DownloadNotifierBridge.finish(this, title, text, ok, color)
                    result.success(null)
                }
                "stop" -> {
                    DownloadService.stop(this)
                    result.success(null)
                }
                "openDownloads" -> {
                    DownloadNotifierBridge.openDownloads(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "toolbox/vault").setMethodCallHandler { call, result ->
            when (call.method) {
                "loadAll" -> vaultExecutor.execute {
                    try {
                        val values = VaultStore.loadAll(this)
                        runOnUiThread { result.success(values) }
                    } catch (error: Exception) {
                        runOnUiThread {
                            result.error("VAULT_FAILED", error.message ?: "读取凭据失败", null)
                        }
                    }
                }
                "save" -> {
                    val platform = call.argument<String>("platform")
                    val value = call.argument<String>("value")
                    if (platform.isNullOrBlank() || value == null) {
                        result.error("BAD_ARGS", "缺少平台或凭据内容", null)
                        return@setMethodCallHandler
                    }
                    vaultExecutor.execute {
                        try {
                            VaultStore.save(this, platform, value)
                            runOnUiThread { result.success(null) }
                        } catch (error: Exception) {
                            runOnUiThread {
                                result.error("VAULT_FAILED", error.message ?: "保存凭据失败", null)
                            }
                        }
                    }
                }
                "remove" -> {
                    val platform = call.argument<String>("platform")
                    if (platform.isNullOrBlank()) {
                        result.error("BAD_ARGS", "缺少平台", null)
                        return@setMethodCallHandler
                    }
                    vaultExecutor.execute {
                        try {
                            VaultStore.remove(this, platform)
                            runOnUiThread { result.success(null) }
                        } catch (error: Exception) {
                            runOnUiThread {
                                result.error("VAULT_FAILED", error.message ?: "删除凭据失败", null)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "toolbox/ffmpeg").setMethodCallHandler { call, result ->
            when (call.method) {
                "run" -> {
                    val raw = call.argument<List<*>>("args")
                    if (raw == null || raw.isEmpty()) {
                        result.error("BAD_ARGS", "缺少 ffmpeg 参数", null)
                        return@setMethodCallHandler
                    }
                    val args = raw.map { it?.toString() ?: "" }
                    ffmpegExecutor.execute {
                        try {
                            val payload = runFfmpeg(args)
                            runOnUiThread { result.success(payload) }
                        } catch (error: Exception) {
                            runOnUiThread {
                                result.error(
                                    "FFMPEG_FAILED",
                                    error.message ?: "ffmpeg 执行失败",
                                    null
                                )
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_PICK_FOLDER) {
            val result = pendingFolder
            pendingFolder = null
            if (result == null) return
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result.success(null)
                return
            }
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (_: Exception) {
                // 系统不要求或不允许持久授权时忽略；实际写入走公共 Download 路径
            }
            val folder = try {
                resolveDownloadFolder(uri)
            } catch (_: Exception) {
                null
            }
            if (folder == null) {
                result.error("UNSUPPORTED_DIR", "只能选择 Download 文件夹内的位置", null)
            } else {
                result.success(folder)
            }
            return
        }
        if (requestCode != REQUEST_PICK_FILE) return
        val result = pendingPick
        pendingPick = null
        if (result == null) return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        filesExecutor.execute {
            try {
                val bytes = readUri(uri)
                runOnUiThread {
                    result.success(Base64.encodeToString(bytes, Base64.NO_WRAP))
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("PICK_FAILED", error.message ?: "读取文件失败", null)
                }
            }
        }
    }

    private fun readUri(uri: Uri): ByteArray {
        val input = contentResolver.openInputStream(uri)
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

    override fun onDestroy() {
        filesExecutor.shutdownNow()
        ffmpegExecutor.shutdownNow()
        vaultExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun runFfmpeg(args: List<String>): Map<String, Any> {
        val binary = File(applicationInfo.nativeLibraryDir, "libffmpeg.so")
        if (!binary.isFile || !binary.canExecute()) {
            throw IllegalStateException("ffmpeg 不可执行：${binary.absolutePath}")
        }
        for (arg in args) {
            if (!arg.startsWith("/")) continue
            val canonical = File(arg).canonicalPath
            if (!isAllowedPath(canonical)) {
                throw SecurityException("不允许的路径")
            }
        }
        val command = ArrayList<String>(args.size + 1)
        command.add(binary.absolutePath)
        command.addAll(args)
        val process = ProcessBuilder(command).redirectErrorStream(true).start()
        val output = StringBuilder()
        try {
            process.inputStream.bufferedReader().use { reader ->
                val buffer = CharArray(4096)
                var kept = 0
                while (true) {
                    val read = reader.read(buffer)
                    if (read < 0) break
                    if (kept < 64 * 1024) {
                        val take = minOf(read, 64 * 1024 - kept)
                        output.append(buffer, 0, take)
                        kept += take
                    }
                }
            }
            val code = process.waitFor()
            return mapOf("code" to code, "output" to output.toString().takeLast(4000))
        } finally {
            process.destroy()
        }
    }

    private fun saveToDownloads(sourcePath: String, fileName: String, folder: String = ""): String {
        val source = File(sourcePath)
        if (!source.isFile) throw IllegalStateException("源文件不存在")

        val canonical = source.canonicalPath
        if (!isAllowedPath(canonical)) throw SecurityException("不允许的文件路径")

        val relativePath = if (folder.isEmpty()) {
            Environment.DIRECTORY_DOWNLOADS
        } else {
            "${Environment.DIRECTORY_DOWNLOADS}/$folder"
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeForFileName(fileName))
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val resolver = contentResolver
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
                .query(
                    uri,
                    arrayOf(MediaStore.MediaColumns.DISPLAY_NAME),
                    null,
                    null,
                    null
                )
                ?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                }
                ?: fileName
            return "Download/$displayName"
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }

    private fun mimeForFileName(fileName: String): String {
        val lower = fileName.lowercase(Locale.ROOT)
        return when {
            lower.endsWith(".mp4") || lower.endsWith(".m4v") -> "video/mp4"
            lower.endsWith(".m4a") -> "audio/mp4"
            lower.endsWith(".aac") -> "audio/aac"
            lower.endsWith(".mp3") -> "audio/mpeg"
            lower.endsWith(".jpg") || lower.endsWith(".jpeg") -> "image/jpeg"
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".webp") -> "image/webp"
            lower.endsWith(".gif") -> "image/gif"
            lower.endsWith(".zip") -> "application/zip"
            lower.endsWith(".tooltheme") -> "application/zip"
            else -> "application/octet-stream"
        }
    }
}