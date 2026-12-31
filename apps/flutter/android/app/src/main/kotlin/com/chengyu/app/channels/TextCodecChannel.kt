package com.chengyu.app.channels

import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.charset.Charset

/** `chengyu/text_codec`：用 Android 内置字符集解码 GB18030 / Big5 等外挂字幕。 */
class TextCodecChannel : MethodChannel.MethodCallHandler {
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
        if (call.method != "decode") {
            result.notImplemented()
            return
        }
        val encoded = call.argument<String>("bytes")
        val charsetName = call.argument<String>("encoding") ?: "UTF-8"
        if (encoded.isNullOrEmpty()) {
            result.success("")
            return
        }
        try {
            val bytes = Base64.decode(encoded, Base64.DEFAULT)
            val charset = try {
                Charset.forName(charsetName)
            } catch (_: Throwable) {
                Charsets.UTF_8
            }
            result.success(String(bytes, charset))
        } catch (error: Exception) {
            result.error("DECODE_FAILED", error.message ?: "文本解码失败", null)
        }
    }

    companion object {
        const val CHANNEL = "chengyu/text_codec"
    }
}
