package com.chengyu.app.channels

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.media.MediaMetadataRetriever
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.roundToInt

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
        if (call.method != METHOD_LOAD_FRAME && call.method != METHOD_CAPTURE_FRAME) {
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
        val capture = call.method == METHOD_CAPTURE_FRAME
        val filter = if (capture) {
            FrameFilter(
                brightness = (call.argument<Number>("brightness")?.toFloat() ?: 0f).coerceIn(-1f, 1f),
                contrast = (call.argument<Number>("contrast")?.toFloat() ?: 0f).coerceIn(-1f, 1f),
                saturation = (call.argument<Number>("saturation")?.toFloat() ?: 0f).coerceIn(-1f, 1f),
                hue = (call.argument<Number>("hue")?.toFloat() ?: 0f).coerceIn(-1f, 1f),
                gamma = (call.argument<Number>("gamma")?.toFloat() ?: 0f).coerceIn(-1f, 1f),
                sharpen = (call.argument<Number>("sharpen")?.toFloat() ?: 0f).coerceIn(0f, 1f),
            )
        } else {
            FrameFilter()
        }
        executor.execute {
            val bytes = try {
                if (capture) {
                    captureFrame(location, contentUri, timeMs, filter)
                } else {
                    extractFrame(location, contentUri, timeMs, width, height)
                }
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
            val quality = 82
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

    private fun captureFrame(
        location: String,
        contentUri: Boolean,
        timeMs: Long,
        filter: FrameFilter,
    ): ByteArray? {
        val retriever = MediaMetadataRetriever()
        try {
            if (contentUri) {
                retriever.setDataSource(activity, Uri.parse(location))
            } else {
                retriever.setDataSource(location)
            }
            val raw = retriever.getFrameAtTime(
                timeMs * 1000L,
                MediaMetadataRetriever.OPTION_CLOSEST,
            ) ?: return null
            var frame = if (raw.config == Bitmap.Config.ARGB_8888) {
                raw
            } else {
                val converted = Bitmap.createBitmap(
                    raw.width,
                    raw.height,
                    Bitmap.Config.ARGB_8888,
                )
                Canvas(converted).drawBitmap(raw, 0f, 0f, null)
                raw.recycle()
                converted
            }
            if (!filter.isIdentity) {
                val painted = applyColorMatrix(frame, filter)
                if (painted !== frame) {
                    frame.recycle()
                    frame = painted
                }
                if (filter.sharpen > 0.01f) {
                    val sharpened = sharpenBitmap(frame, filter.sharpen * 0.45f)
                    frame.recycle()
                    frame = sharpened
                }
            }
            val output = ByteArrayOutputStream()
            frame.compress(Bitmap.CompressFormat.JPEG, 95, output)
            frame.recycle()
            return output.toByteArray()
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // 释放失败不影响截图结果
            }
        }
    }

    private fun applyColorMatrix(bitmap: Bitmap, filter: FrameFilter): Bitmap {
        val saturation = ColorMatrix()
        saturation.setSaturation((1f + filter.saturation).coerceIn(0f, 2f))
        val hue = ColorMatrix()
        val degrees = filter.hue * 180f
        hue.setRotate(0, degrees)
        hue.setRotate(1, degrees)
        hue.setRotate(2, degrees)
        val contrast = 1f + filter.contrast
        val translate = 128f * (1f - contrast) + filter.brightness * 96f
        val scale = (1f + filter.gamma * 0.5f).coerceIn(0.4f, 2f)
        val brightnessContrast = ColorMatrix(
            floatArrayOf(
                contrast * scale, 0f, 0f, 0f, translate,
                0f, contrast * scale, 0f, 0f, translate,
                0f, 0f, contrast * scale, 0f, translate,
                0f, 0f, 0f, 1f, 0f,
            ),
        )
        val combined = ColorMatrix()
        combined.postConcat(saturation)
        combined.postConcat(hue)
        combined.postConcat(brightnessContrast)
        val result = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(result)
        val paint = Paint(Paint.FILTER_BITMAP_FLAG)
        paint.colorFilter = ColorMatrixColorFilter(combined)
        canvas.drawBitmap(bitmap, 0f, 0f, paint)
        return result
    }

    private fun sharpenBitmap(bitmap: Bitmap, amount: Float): Bitmap {
        val width = bitmap.width
        val height = bitmap.height
        if (width < 3 || height < 3) return bitmap
        val source = IntArray(width * height)
        bitmap.getPixels(source, 0, width, 0, 0, width, height)
        val output = IntArray(width * height)
        val center = 1f + 4f * amount
        for (y in 0 until height) {
            for (x in 0 until width) {
                val index = y * width + x
                if (x == 0 || y == 0 || x == width - 1 || y == height - 1) {
                    output[index] = source[index]
                    continue
                }
                val c = source[index]
                val up = source[index - width]
                val down = source[index + width]
                val left = source[index - 1]
                val right = source[index + 1]
                val a = channel(c, 24).toFloat() * center -
                    (channel(up, 24) + channel(down, 24) + channel(left, 24) + channel(right, 24)) * amount
                val r = channel(c, 16).toFloat() * center -
                    (channel(up, 16) + channel(down, 16) + channel(left, 16) + channel(right, 16)) * amount
                val g = channel(c, 8).toFloat() * center -
                    (channel(up, 8) + channel(down, 8) + channel(left, 8) + channel(right, 8)) * amount
                val b = channel(c, 0).toFloat() * center -
                    (channel(up, 0) + channel(down, 0) + channel(left, 0) + channel(right, 0)) * amount
                output[index] = (clampByte(a) shl 24) or
                    (clampByte(r) shl 16) or
                    (clampByte(g) shl 8) or
                    clampByte(b)
            }
        }
        val result = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        result.setPixels(output, 0, width, 0, 0, width, height)
        return result
    }

    private fun channel(color: Int, shift: Int): Int = (color shr shift) and 0xFF

    private fun clampByte(value: Float): Int = value.roundToInt().coerceIn(0, 255)

    private data class FrameFilter(
        val brightness: Float = 0f,
        val contrast: Float = 0f,
        val saturation: Float = 0f,
        val hue: Float = 0f,
        val gamma: Float = 0f,
        val sharpen: Float = 0f,
    ) {
        val isIdentity: Boolean
            get() = kotlin.math.abs(brightness) < 0.001f &&
                kotlin.math.abs(contrast) < 0.001f &&
                kotlin.math.abs(saturation) < 0.001f &&
                kotlin.math.abs(hue) < 0.001f &&
                kotlin.math.abs(gamma) < 0.001f &&
                kotlin.math.abs(sharpen) < 0.001f
    }

    companion object {
        const val CHANNEL = "chengyu/video_frames"
        private const val METHOD_LOAD_FRAME = "loadFrame"
        private const val METHOD_CAPTURE_FRAME = "captureFrame"
    }
}
