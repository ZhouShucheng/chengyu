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
private const val MAX_PICK_BYTES = 32 * 1024 * 1024
private const val PUBLIC_WORK_DIR = ".toolbox"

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
    private val pendingStorageResults = ArrayList<MethodChannel.Result>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestNotificationPermission()
    }

    private fun publicDownloadsDir(): String =
        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS).absolutePath

    private fun directWorkDir(): File = File(publicDownloadsDir(), PUBLIC_WORK_DIR)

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
                "saveToDownloads" -> {
                    val path = call.argument<String>("path")
                    val fileName = call.argument<String>("fileName")
                    if (path.isNullOrBlank() || fileName.isNullOrBlank()) {
                        result.error("BAD_ARGS", "缺少文件路径或文件名", null)
                        return@setMethodCallHandler
                    }
                    filesExecutor.execute {
                        try {
                            val saved = saveToDownloads(path, fileName)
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
        val roots = listOf(
            filesDir.canonicalPath,
            cacheDir.canonicalPath,
            directWorkDir().canonicalPath
        )
        for (arg in args) {
            if (!arg.startsWith("/")) continue
            val canonical = File(arg).canonicalPath
            if (roots.none { canonical == it || canonical.startsWith("$it${File.separator}") }) {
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

    private fun saveToDownloads(sourcePath: String, fileName: String): String {
        val source = File(sourcePath)
        if (!source.isFile) throw IllegalStateException("源文件不存在")

        val canonical = source.canonicalPath
        val roots = listOf(
            filesDir.canonicalPath,
            cacheDir.canonicalPath,
            directWorkDir().canonicalPath
        )
        val allowed = roots.any { canonical == it || canonical.startsWith("$it${File.separator}") }
        if (!allowed) throw SecurityException("不允许的文件路径")

        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeForFileName(fileName))
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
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