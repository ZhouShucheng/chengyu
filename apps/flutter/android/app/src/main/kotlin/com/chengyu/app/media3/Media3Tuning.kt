package com.chengyu.app.media3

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

/** 视频画面滤镜：亮度 / 对比度 / 饱和度，范围 [-1, 1]，0 为原画。 */
data class FilterValues(
    val brightness: Float = 0f,
    val contrast: Float = 0f,
    val saturation: Float = 0f,
) {
    val isIdentity: Boolean
        get() = abs(brightness) < 0.001f && abs(contrast) < 0.001f && abs(saturation) < 0.001f

    companion object {
        fun fromRaw(brightness: Double?, contrast: Double?, saturation: Double?): FilterValues =
            FilterValues(
                brightness = (brightness ?: 0.0).toFloat().coerceIn(-1f, 1f),
                contrast = (contrast ?: 0.0).toFloat().coerceIn(-1f, 1f),
                saturation = (saturation ?: 0.0).toFloat().coerceIn(-1f, 1f),
            )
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
