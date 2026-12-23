package com.chengyu.app.channels

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** `chengyu/app`：把任务切到后台回到桌面、用系统浏览器打开链接。 */
class AppChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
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
            METHOD_MOVE_TO_BACKGROUND -> {
                activity.moveTaskToBack(true)
                result.success(null)
            }
            METHOD_OPEN_URL -> openUrl(call.argument<String>("url"), result)
            else -> result.notImplemented()
        }
    }

    /** 交给系统浏览器 / 默认应用打开，不内置任何渲染。 */
    private fun openUrl(url: String?, result: MethodChannel.Result) {
        val target = url?.trim().orEmpty()
        if (!target.startsWith("https://") && !target.startsWith("http://")) {
            result.error("bad_args", "unsupported url", null)
            return
        }
        try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(target)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            result.success(true)
        } catch (error: Throwable) {
            result.error("open_failed", "no activity for url", null)
        }
    }

    companion object {
        const val CHANNEL = "chengyu/app"
        const val METHOD_MOVE_TO_BACKGROUND = "moveToBackground"
        const val METHOD_OPEN_URL = "openUrl"
    }
}