package com.mytoolbox.toolbox_app.channels

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import com.mytoolbox.toolbox_app.DownloadNotifierBridge
import com.mytoolbox.toolbox_app.DownloadService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** `chengyu/notify`：下载通知、前台服务与通知权限。 */
class NotifyChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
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

    fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        activity.requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_NOTIFICATION_PERMISSION,
        )
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            METHOD_REQUEST_PERMISSION -> {
                requestNotificationPermission()
                result.success(null)
            }
            METHOD_START -> {
                DownloadService.start(
                    activity,
                    call.argument<String>(ARG_TITLE) ?: DEFAULT_TITLE,
                    call.argument<String>(ARG_TEXT) ?: DEFAULT_TEXT,
                    call.argument<Double>(ARG_PROGRESS) ?: 0.0,
                    call.argument<Int>(ARG_COLOR),
                )
                result.success(null)
            }
            METHOD_UPDATE -> {
                DownloadNotifierBridge.update(
                    activity,
                    call.argument<String>(ARG_TITLE) ?: DEFAULT_TITLE,
                    call.argument<String>(ARG_TEXT) ?: DEFAULT_TEXT,
                    call.argument<Double>(ARG_PROGRESS) ?: 0.0,
                    call.argument<Int>(ARG_COLOR),
                )
                result.success(null)
            }
            METHOD_FINISH -> {
                DownloadNotifierBridge.finish(
                    activity,
                    call.argument<String>(ARG_TITLE) ?: DEFAULT_TITLE,
                    call.argument<String>(ARG_TEXT) ?: "已完成",
                    call.argument<Boolean>(ARG_OK) ?: true,
                    call.argument<Int>(ARG_COLOR),
                )
                result.success(null)
            }
            METHOD_STOP -> {
                DownloadService.stop(activity)
                result.success(null)
            }
            METHOD_OPEN_DOWNLOADS -> {
                DownloadNotifierBridge.openDownloads(activity)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        const val CHANNEL = "chengyu/notify"

        const val METHOD_REQUEST_PERMISSION = "requestPermission"
        const val METHOD_START = "start"
        const val METHOD_UPDATE = "update"
        const val METHOD_FINISH = "finish"
        const val METHOD_STOP = "stop"
        const val METHOD_OPEN_DOWNLOADS = "openDownloads"

        const val ARG_TITLE = "title"
        const val ARG_TEXT = "text"
        const val ARG_PROGRESS = "progress"
        const val ARG_OK = "ok"
        const val ARG_COLOR = "color"

        private const val DEFAULT_TITLE = "下载"
        private const val DEFAULT_TEXT = "正在下载"
        private const val REQUEST_NOTIFICATION_PERMISSION = 1001
    }
}
