package com.chengyu.app.channels

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.util.Rational
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

/**
 * `chengyu/player_system`：播放器亮度、音量、画中画与朝向能力。
 * 亮度只改当前窗口，不改系统亮度；音量调节系统媒体音量。
 */
class PlayerSystemChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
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
            METHOD_GET_BRIGHTNESS -> result.success(getBrightness())
            METHOD_SET_BRIGHTNESS -> {
                val raw = call.argument<Number>("value")
                if (raw == null) {
                    result.error("BAD_ARGS", "缺少亮度值", null)
                    return
                }
                val value = raw.toFloat().coerceIn(0.05f, 1f)
                activity.runOnUiThread {
                    val params = activity.window.attributes
                    params.screenBrightness = value
                    activity.window.attributes = params
                }
                result.success(null)
            }
            METHOD_RESET_BRIGHTNESS -> {
                activity.runOnUiThread {
                    val params = activity.window.attributes
                    params.screenBrightness = android.view.WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    activity.window.attributes = params
                }
                result.success(null)
            }
            METHOD_GET_VOLUME -> result.success(getVolume())
            METHOD_SET_VOLUME -> {
                val raw = call.argument<Number>("value")
                if (raw == null) {
                    result.error("BAD_ARGS", "缺少音量值", null)
                    return
                }
                val volume = raw.toFloat().coerceIn(0f, 1f)
                setVolume(volume)
                result.success(null)
            }
            METHOD_IS_PIP_SUPPORTED -> result.success(supportsPictureInPicture())
            METHOD_ENTER_PIP -> enterPictureInPicture(call, result)
            else -> result.notImplemented()
        }
    }

    fun notifyPictureInPictureChanged(active: Boolean) {
        activity.runOnUiThread {
            channel?.invokeMethod("pipChanged", mapOf("active" to active))
        }
    }

    private fun supportsPictureInPicture(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return activity.packageManager.hasSystemFeature(
            PackageManager.FEATURE_PICTURE_IN_PICTURE,
        )
    }

    private fun enterPictureInPicture(call: MethodCall, result: MethodChannel.Result) {
        if (!supportsPictureInPicture()) {
            result.success(false)
            return
        }
        val raw = call.argument<Number>("aspectRatio")?.toDouble() ?: (16.0 / 9.0)
        val ratio = if (raw.isFinite() && raw > 0.0) raw.coerceIn(0.43, 2.38) else 16.0 / 9.0
        activity.runOnUiThread {
            try {
                val params = PictureInPictureParams.Builder()
                    .setAspectRatio(Rational((ratio * 1000).roundToInt(), 1000))
                    .build()
                val entered = activity.enterPictureInPictureMode(params)
                result.success(entered)
            } catch (error: Exception) {
                result.error("PIP_FAILED", error.message ?: "无法进入画中画", null)
            }
        }
    }

    private fun getBrightness(): Double {
        val value = activity.window.attributes.screenBrightness
        return if (value >= 0f) value.toDouble() else 0.5
    }

    private fun audioManager(): AudioManager =
        activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private fun getVolume(): Double {
        val manager = audioManager()
        val max = manager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) return 0.0
        return manager.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max
    }

    private fun setVolume(value: Float) {
        val manager = audioManager()
        val max = manager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) return
        val target = (value * max).roundToInt().coerceIn(0, max)
        try {
            manager.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
        } catch (_: SecurityException) {
            // 免打扰等系统策略拒绝时保持原音量
        }
    }

    companion object {
        const val CHANNEL = "chengyu/player_system"
        const val METHOD_GET_BRIGHTNESS = "getBrightness"
        const val METHOD_SET_BRIGHTNESS = "setBrightness"
        const val METHOD_RESET_BRIGHTNESS = "resetBrightness"
        const val METHOD_GET_VOLUME = "getVolume"
        const val METHOD_SET_VOLUME = "setVolume"
        const val METHOD_IS_PIP_SUPPORTED = "isPictureInPictureSupported"
        const val METHOD_ENTER_PIP = "enterPictureInPicture"
    }
}
