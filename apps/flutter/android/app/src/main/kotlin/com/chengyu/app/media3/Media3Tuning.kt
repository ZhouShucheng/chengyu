package com.chengyu.app.media3

import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.ConvolutionFunction1D
import androidx.media3.effect.SeparableConvolution
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

/** 视频解码器偏好：自动 / 优先硬件 / 优先软件。 */
enum class DecoderPreference {
    AUTO,
    HARDWARE,
    SOFTWARE;

    companion object {
        fun from(raw: String?): DecoderPreference = when (raw?.trim()?.lowercase()) {
            "hardware" -> HARDWARE
            "software" -> SOFTWARE
            else -> AUTO
        }
    }
}

/** 视频画面滤镜：亮度 / 对比度 / 饱和度 / 色相 / 伽马 / 锐化，范围 [-1, 1]，0 为原画。 */
data class FilterValues(
    val brightness: Float = 0f,
    val contrast: Float = 0f,
    val saturation: Float = 0f,
    val hue: Float = 0f,
    val gamma: Float = 0f,
    val sharpen: Float = 0f,
) {
    val isIdentity: Boolean
        get() = abs(brightness) < 0.001f &&
            abs(contrast) < 0.001f &&
            abs(saturation) < 0.001f &&
            abs(hue) < 0.001f &&
            abs(gamma) < 0.001f &&
            abs(sharpen) < 0.001f

    companion object {
        fun fromRaw(
            brightness: Double?,
            contrast: Double?,
            saturation: Double?,
            hue: Double? = null,
            gamma: Double? = null,
            sharpen: Double? = null,
        ): FilterValues =
            FilterValues(
                brightness = (brightness ?: 0.0).toFloat().coerceIn(-1f, 1f),
                contrast = (contrast ?: 0.0).toFloat().coerceIn(-1f, 1f),
                saturation = (saturation ?: 0.0).toFloat().coerceIn(-1f, 1f),
                hue = (hue ?: 0.0).toFloat().coerceIn(-1f, 1f),
                gamma = (gamma ?: 0.0).toFloat().coerceIn(-1f, 1f),
                sharpen = (sharpen ?: 0.0).toFloat().coerceIn(-1f, 1f),
            )
    }
}

/**
 * 3 抽头可分离锐化卷积：中心 1 + 2a，两侧 -a，权重和为 1。
 * 使用连续核函数以匹配 `SeparableConvolution` 的查找表。
 */
@UnstableApi
class SharpenConvolution(private val amount: Float) : SeparableConvolution() {
    override fun getConvolution(presentationTimeUs: Long): ConvolutionFunction1D =
        object : ConvolutionFunction1D {
            override fun domainStart(): Float = -1.5f
            override fun domainEnd(): Float = 1.5f
            override fun value(samplePosition: Float): Float {
                val distance = abs(samplePosition)
                return when {
                    distance < 0.5f -> 1f + 2f * amount
                    distance < 1.5f -> -amount
                    else -> 0f
                }
            }
        }
}

/** 视频显示宽高与 Dart 侧需施加的顺时针旋转角度（纯 Kotlin，便于 JVM 单测）。 */
data class VideoDisplaySize(
    val width: Int,
    val height: Int,
    val rotationDegrees: Int,
)

/**
 * Media3 视频尺寸换算。
 *
 * - `VideoSize` 已包含旋转后的宽高，直接输出到 Surface 时只需按像素比计算显示宽度并交给
 *   Dart 侧 `RotatedBox` 旋转（与 `video_player_android` 一致）。
 * - effect pipeline 的输出已经由 GL 旋转到正向，因此滤镜态不再叠加 `RotatedBox`，
 *   输出的纹理尺寸直接使用旋转后的显示宽高。
 */
object Media3VideoSizing {
    fun fromVideoSize(
        width: Int,
        height: Int,
        pixelWidthHeightRatio: Float,
        rotationDegrees: Int,
        handlesCropAndRotation: Boolean,
        effectsEnabled: Boolean,
    ): VideoDisplaySize {
        if (width <= 0 || height <= 0) return VideoDisplaySize(0, 0, 0)
        val ratio = if (pixelWidthHeightRatio > 0f) pixelWidthHeightRatio else 1f
        val displayWidth = max(1, (width * ratio).roundToInt())
        val correction =
            if (!handlesCropAndRotation && !effectsEnabled) {
                validRotation(rotationDegrees)
            } else {
                0
            }
        return VideoDisplaySize(displayWidth, height, correction)
    }

    fun fromFormat(
        width: Int,
        height: Int,
        pixelWidthHeightRatio: Float,
        rotationDegrees: Int,
        handlesCropAndRotation: Boolean,
        effectsEnabled: Boolean,
    ): VideoDisplaySize {
        if (width <= 0 || height <= 0) return VideoDisplaySize(0, 0, 0)
        val rotation = validRotation(rotationDegrees)
        var swappedWidth = width
        var swappedHeight = height
        var ratio = if (pixelWidthHeightRatio > 0f) pixelWidthHeightRatio else 1f
        if (rotation == 90 || rotation == 270) {
            val swap = swappedWidth
            swappedWidth = swappedHeight
            swappedHeight = swap
            ratio = 1f / ratio
        }
        val displayWidth = max(1, (swappedWidth * ratio).roundToInt())
        val correction =
            if (!handlesCropAndRotation && !effectsEnabled) rotation else 0
        return VideoDisplaySize(displayWidth, swappedHeight, correction)
    }

    private fun validRotation(degrees: Int): Int {
        val normalized = ((degrees % 360) + 360) % 360
        return if (normalized == 90 || normalized == 180 || normalized == 270) {
            normalized
        } else {
            0
        }
    }
}

/** 五段均衡器的频段映射与增益换算（纯 Kotlin，便于 JVM 单测）。 */
object EqualizerTuning {
    val targetFrequenciesHz: IntArray = intArrayOf(60, 230, 910, 3600, 14000)
    const val BAND_COUNT = 5

    fun clampBandGains(raw: List<Double>?): List<Float> {
        val result = MutableList(BAND_COUNT) { 0f }
        if (raw == null) return result
        for (index in 0 until minOf(raw.size, BAND_COUNT)) {
            result[index] = raw[index].toFloat().coerceIn(-1f, 1f)
        }
        return result
    }

    fun bandIndexForCenterHz(centerHz: Int): Int {
        var best = 0
        var bestDistance = Int.MAX_VALUE
        for (index in targetFrequenciesHz.indices) {
            val distance = abs(centerHz - targetFrequenciesHz[index])
            if (distance < bestDistance) {
                bestDistance = distance
                best = index
            }
        }
        return best
    }

    fun bandLevelForGain(gain: Float, minLevel: Short, maxLevel: Short): Short {
        val maxAbs = max(abs(minLevel.toInt()), abs(maxLevel.toInt())).coerceAtLeast(1)
        val normalized = gain.toFloat().coerceIn(-1f, 1f)
        val level = (normalized * maxAbs).roundToInt()
        return level.coerceIn(minLevel.toInt(), maxLevel.toInt()).toShort()
    }
}
