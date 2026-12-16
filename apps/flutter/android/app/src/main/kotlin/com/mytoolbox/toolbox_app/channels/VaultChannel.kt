package com.mytoolbox.toolbox_app.channels

import android.app.Activity
import com.mytoolbox.toolbox_app.VaultStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/** `toolbox/vault`：Android Keystore 加密保存平台凭据。 */
class VaultChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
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
            METHOD_LOAD_ALL -> executor.execute {
                try {
                    val values = VaultStore.loadAll(context)
                    activity.runOnUiThread { result.success(values) }
                } catch (error: Exception) {
                    activity.runOnUiThread {
                        result.error("VAULT_FAILED", error.message ?: "读取凭据失败", null)
                    }
                }
            }
            METHOD_SAVE -> {
                val platform = call.argument<String>(ARG_PLATFORM)
                val value = call.argument<String>(ARG_VALUE)
                if (platform.isNullOrBlank() || value == null) {
                    result.error("BAD_ARGS", "缺少平台或凭据内容", null)
                    return
                }
                executor.execute {
                    try {
                        VaultStore.save(context, platform, value)
                        activity.runOnUiThread { result.success(null) }
                    } catch (error: Exception) {
                        activity.runOnUiThread {
                            result.error("VAULT_FAILED", error.message ?: "保存凭据失败", null)
                        }
                    }
                }
            }
            METHOD_REMOVE -> {
                val platform = call.argument<String>(ARG_PLATFORM)
                if (platform.isNullOrBlank()) {
                    result.error("BAD_ARGS", "缺少平台", null)
                    return
                }
                executor.execute {
                    try {
                        VaultStore.remove(context, platform)
                        activity.runOnUiThread { result.success(null) }
                    } catch (error: Exception) {
                        activity.runOnUiThread {
                            result.error("VAULT_FAILED", error.message ?: "删除凭据失败", null)
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        const val CHANNEL = "toolbox/vault"

        const val METHOD_LOAD_ALL = "loadAll"
        const val METHOD_SAVE = "save"
        const val METHOD_REMOVE = "remove"

        const val ARG_PLATFORM = "platform"
        const val ARG_VALUE = "value"
    }
}
