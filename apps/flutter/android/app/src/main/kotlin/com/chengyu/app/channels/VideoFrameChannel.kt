package com.chengyu.app.channels

import android.app.Activity
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * `chengyu/video_frames`：按时间点从本地视频抽一帧压缩 JPEG，供进度条长按预览使用。
 * 只读用户指定的本地文件 / MediaStore URI，不落盘，失败返回 null 由 Dart 侧显示占位。
 */
class VideoFrameChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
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
        if (call.method != METHOD_LOAD_FRAME) {
            result.notImplemented()
            return
        }
        val location = call.argument<String>("location")
        if (location.isNullOrBlank()) {
            result.success(null)
            return
        }
        val contentUri = call.argument<Boolean>("contentUri") ?: false
        val timeMs = (call.argument<Number>("timeMs") ?: 0).toLong().coerceAtLeast(0)
        val width = (call.argument<Number>("width") ?: 320).toInt().coerceIn(64, 1280)
        val height = (call.argument<Number>("height") ?: 180).toInt().coerceIn(64, 1280)
        executor.execute {
            val bytes = try {
                extractFrame(location, contentUri, timeMs, width, height)
            } catch (_: Exception) {
                null
            }
            activity.runOnUiThread { result.success(bytes) }
        }
    }

    private fun extractFrame(
        location: String,
        contentUri: Boolean,
        timeMs: Long,
        width: Int,
        height: Int,
    ): ByteArray? {
        val retriever = MediaMetadataRetriever()
        try {
            if (contentUri) {
                retriever.setDataSource(activity, Uri.parse(location))
            } else {
                retriever.setDataSource(location)
            }
            val frame: Bitmap = retriever.getScaledFrameAtTime(
                timeMs * 1000L,
                MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                width,
                height,
            ) ?: return null
            const val quality = 82
            val output = ByteArrayOutputStream()
            frame.compress(Bitmap.CompressFormat.JPEG, quality, output)
            frame.recycle()
            return output.toByteArray()
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // 释放失败不影响预览结果
            }
        }
    }

    companion object {
        const val CHANNEL = "chengyu/video_frames"
        private const val METHOD_LOAD_FRAME = "loadFrame"
    }
}
