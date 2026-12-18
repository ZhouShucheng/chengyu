package com.chengyu.app.channels

import android.app.Activity
import android.os.Environment
import com.chengyu.app.storage.PathPolicy
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.Timer
import java.util.TimerTask

/** `chengyu/ffmpeg`：执行 nativeLibraryDir 里的 ffmpeg（合流 / 抽轨 / 版本检查）。 */
class FfmpegChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val context = activity.applicationContext
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null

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
            METHOD_RUN -> {
                val raw = call.argument<List<*>>(ARG_ARGS)
                if (raw == null || raw.isEmpty()) {
                    result.error("BAD_ARGS", "缺少 ffmpeg 参数", null)
                    return
                }
                val args = raw.map { it?.toString() ?: "" }
                executor.execute {
                    try {
                        val payload = runFfmpeg(args)
                        activity.runOnUiThread { result.success(payload) }
                    } catch (error: Exception) {
                        activity.runOnUiThread {
                            result.error("FFMPEG_FAILED", error.message ?: "ffmpeg 执行失败", null)
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun isAllowedPath(canonical: String): Boolean = PathPolicy.isAllowedPath(
        canonical,
        listOf(context.filesDir.canonicalPath, context.cacheDir.canonicalPath),
        File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                .absolutePath,
        ).canonicalPath,
    )

    private fun runFfmpeg(args: List<String>): Map<String, Any> {
        val binary = File(context.applicationInfo.nativeLibraryDir, "libffmpeg.so")
        if (!binary.isFile || !binary.canExecute()) {
            throw IllegalStateException("ffmpeg 不可执行：${binary.absolutePath}")
        }
        for (arg in args) {
            if (arg.startsWith("/")) {
                val canonical = File(arg).canonicalPath
                if (!isAllowedPath(canonical)) {
                    throw SecurityException("不允许的路径")
                }
                continue
            }
            if (LoopbackClipUrl.matches(arg)) continue
            if (Regex("^[a-zA-Z][a-zA-Z0-9+.-]*:").containsMatchIn(arg)) {
                throw SecurityException("不允许的协议")
            }
        }
        val command = ArrayList<String>(args.size + 1)
        command.add(binary.absolutePath)
        command.addAll(args)
        val process = ProcessBuilder(command).redirectErrorStream(true).start()
        val watchdog = Timer(true)
        watchdog.schedule(
            object : TimerTask() {
                override fun run() {
                    process.destroy()
                }
            },
            MAX_RUN_MS,
        )
        val output = StringBuilder()
        try {
            process.inputStream.bufferedReader().use { reader ->
                val buffer = CharArray(4096)
                var kept = 0
                while (true) {
                    val read = reader.read(buffer)
                    if (read < 0) break
                    if (kept < MAX_OUTPUT_CHARS) {
                        val take = minOf(read, MAX_OUTPUT_CHARS - kept)
                        output.append(buffer, 0, take)
                        kept += take
                    }
                }
            }
            val code = process.waitFor()
            return mapOf("code" to code, "output" to output.toString().takeLast(4000))
        } finally {
            watchdog.cancel()
            process.destroy()
        }
    }

    companion object {
        const val CHANNEL = "chengyu/ffmpeg"

        /** 只允许 Dart 本地 Range 代理的一次性回环地址。 */
        private val LoopbackClipUrl = Regex(
            "^http://127\\.0\\.0\\.1:[0-9]{1,5}/clip/[a-f0-9]{32}/input\\.[a-z0-9]{1,8}$",
        )

        const val METHOD_RUN = "run"
        const val ARG_ARGS = "args"

        private const val MAX_OUTPUT_CHARS = 64 * 1024
        private const val MAX_RUN_MS = 10 * 60 * 1000L
    }
}
