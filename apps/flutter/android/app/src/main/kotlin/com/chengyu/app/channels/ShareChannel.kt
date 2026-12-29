package com.chengyu.app.channels

import android.app.Activity
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** `chengyu/share`：把一个本地视频交给系统分享面板，不经过任何服务器。 */
class ShareChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            METHOD_SHARE_FILE -> shareFile(
                call.argument<String>("uri"),
                call.argument<Boolean>("isContentUri") ?: false,
                call.argument<String>("title"),
                result,
            )
            else -> result.notImplemented()
        }
    }

    private fun shareFile(
        raw: String?,
        isContentUri: Boolean,
        title: String?,
        result: MethodChannel.Result,
    ) {
        val target = raw?.trim().orEmpty()
        if (target.isEmpty()) {
            result.error("bad_args", "missing uri", null)
            return
        }
        try {
            val uri: Uri = if (isContentUri || target.startsWith("content://")) {
                Uri.parse(target)
            } else {
                val file = File(target)
                if (!file.exists()) {
                    result.error("missing", "file not found", null)
                    return
                }
                FileProvider.getUriForFile(
                    activity,
                    "${activity.packageName}.fileprovider",
                    file,
                )
            }
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = mimeFor(target)
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!title.isNullOrBlank()) putExtra(Intent.EXTRA_TITLE, title)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(intent, title?.takeIf { it.isNotBlank() } ?: "分享")
            chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            activity.startActivity(chooser)
            result.success(null)
        } catch (error: Exception) {
            result.error("share_failed", error.message, null)
        }
    }

    private fun mimeFor(path: String): String {
        val lower = path.lowercase()
        return when {
            lower.endsWith(".m4v") -> "video/x-m4v"
            else -> "video/*"
        }
    }

    companion object {
        const val CHANNEL = "chengyu/share"
        const val METHOD_SHARE_FILE = "shareFile"
    }
}