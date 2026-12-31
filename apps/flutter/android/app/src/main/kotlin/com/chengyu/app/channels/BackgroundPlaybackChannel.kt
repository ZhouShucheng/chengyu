package com.chengyu.app.channels

import android.content.Context
import com.chengyu.app.MediaPlaybackService
import com.chengyu.app.PlaybackNotificationBridge
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** `chengyu/background_playback`：驱动 Android 后台播放前台服务与通知按钮回传。 */
class BackgroundPlaybackChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        PlaybackNotificationBridge.listener = { action ->
            channel?.invokeMethod("action", action)
        }
    }

    fun dispose() {
        PlaybackNotificationBridge.listener = null
        channel?.setMethodCallHandler(null)
        channel = null
        MediaPlaybackService.stop(context)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val title = call.argument<String>("title") ?: "正在播放"
        val text = call.argument<String>("text") ?: ""
        val playing = call.argument<Boolean>("playing") != false
        when (call.method) {
            "start" -> {
                MediaPlaybackService.start(context, title, text, playing)
                result.success(null)
            }
            "update" -> {
                MediaPlaybackService.update(context, title, text, playing)
                result.success(null)
            }
            "stop" -> {
                MediaPlaybackService.stop(context)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        const val CHANNEL = "chengyu/background_playback"
    }
}
