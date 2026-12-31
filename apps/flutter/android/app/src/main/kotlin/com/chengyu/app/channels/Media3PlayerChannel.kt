package com.chengyu.app.channels

import android.content.Context
import com.chengyu.app.media3.DecoderPreference
import com.chengyu.app.media3.FilterValues
import com.chengyu.app.media3.Media3VideoPlayer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/**
 * `chengyu/media3_player`：Android 自建 Media3 视频控制层。
 *
 * 每个视频创建一个原生 ExoPlayer + Flutter 外部纹理，Dart 侧通过 `getState`
 * 轮询状态，通过独立方法切换音轨 / 字幕 / 滤镜 / 均衡器 / 解码器。
 */
class Media3PlayerChannel(
    private val context: Context,
    private val textureRegistry: TextureRegistry,
    private val messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private val players = mutableMapOf<Long, Media3VideoPlayer>()
    private var nextPlayerId = 1L

    fun register() {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        channel = null
        players.values.toList().forEach { it.release() }
        players.clear()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                METHOD_CREATE -> create(call, result)
                METHOD_DISPOSE -> {
                    val player = findPlayer(call, result) ?: return
                    players.remove(playerId(call))
                    player.release()
                    result.success(null)
                }
                METHOD_GET_STATE -> {
                    val player = findPlayer(call, result) ?: return
                    result.success(player.state())
                }
                METHOD_PLAY -> withPlayer(call, result) { it.play() }
                METHOD_PAUSE -> withPlayer(call, result) { it.pause() }
                METHOD_SEEK -> {
                    val position = call.argument<Number>("positionMs")?.toLong()
                    if (position == null) {
                        result.error("BAD_ARGS", "缺少跳转位置", null)
                        return
                    }
                    withPlayer(call, result) { it.seek(position) }
                }
                METHOD_SET_SPEED -> {
                    val speed = call.argument<Number>("speed")?.toDouble()
                    if (speed == null || !speed.isFinite() || speed <= 0.0) {
                        result.error("BAD_ARGS", "倍速无效", null)
                        return
                    }
                    withPlayer(call, result) { it.setSpeed(speed) }
                }
                METHOD_SET_VOLUME -> {
                    val volume = call.argument<Number>("volume")?.toDouble()
                    if (volume == null || !volume.isFinite()) {
                        result.error("BAD_ARGS", "音量无效", null)
                        return
                    }
                    withPlayer(call, result) { it.setVolume(volume) }
                }
                METHOD_SELECT_AUDIO_TRACK -> {
                    val trackId = call.argument<String>("trackId")
                    withPlayer(call, result) { it.selectAudioTrack(trackId) }
                }
                METHOD_SELECT_SUBTITLE_TRACK -> {
                    val trackId = call.argument<String>("trackId")
                    withPlayer(call, result) { it.selectSubtitleTrack(trackId) }
                }
                METHOD_ADD_SUBTITLE -> addSubtitle(call, result)
                METHOD_SET_VIDEO_FILTER -> {
                    val filter = FilterValues.fromRaw(
                        call.argument<Number>("brightness")?.toDouble(),
                        call.argument<Number>("contrast")?.toDouble(),
                        call.argument<Number>("saturation")?.toDouble(),
                        call.argument<Number>("hue")?.toDouble(),
                        call.argument<Number>("gamma")?.toDouble(),
                        call.argument<Number>("sharpen")?.toDouble(),
                    )
                    withPlayer(call, result) { it.setVideoFilter(filter) }
                }
                METHOD_SET_EQUALIZER -> {
                    val enabled = call.argument<Boolean>("enabled") == true
                    val rawBands = (call.arguments as? Map<*, *>)?.get("bands") as? List<*>
                    val bands = rawBands
                        ?.mapNotNull { (it as? Number)?.toDouble() }
                        ?: emptyList()
                    withPlayer(call, result) { it.setEqualizer(enabled, bands) }
                }
                METHOD_SET_DECODER_PREFERENCE -> {
                    val preference = DecoderPreference.from(
                        call.argument<String>("preference"),
                    )
                    withPlayer(call, result) { it.setDecoderPreference(preference) }
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("PLAYER_ERROR", error.message ?: "播放器操作失败", null)
        }
    }

    private fun create(call: MethodCall, result: MethodChannel.Result) {
        val uri = call.argument<String>("uri")?.trim()
        if (uri.isNullOrEmpty()) {
            result.error("BAD_ARGS", "缺少媒体地址", null)
            return
        }
        val contentType = call.argument<String>("contentType") ?: "file"
        val player = Media3VideoPlayer(
            context = context,
            textureRegistry = textureRegistry,
            uriString = uri,
            contentType = contentType,
        )
        val id = nextPlayerId++
        players[id] = player
        result.success(
            mapOf(
                "playerId" to id,
                "textureId" to player.textureId,
            ),
        )
    }

    private fun addSubtitle(call: MethodCall, result: MethodChannel.Result) {
        val player = findPlayer(call, result) ?: return
        val path = call.argument<String>("path")?.trim()
        if (path.isNullOrEmpty()) {
            result.error("BAD_ARGS", "缺少字幕文件路径", null)
            return
        }
        val label = call.argument<String>("label") ?: "外挂字幕"
        val language = call.argument<String>("language")
        val mimeType = call.argument<String>("mimeType")
        val id = player.addSubtitle(path, label, language, mimeType)
        result.success(mapOf("id" to id))
    }

    private fun withPlayer(
        call: MethodCall,
        result: MethodChannel.Result,
        action: (Media3VideoPlayer) -> Unit,
    ) {
        val player = findPlayer(call, result) ?: return
        action(player)
        result.success(null)
    }

    private fun playerId(call: MethodCall): Long =
        call.argument<Number>("playerId")?.toLong() ?: -1L

    private fun findPlayer(call: MethodCall, result: MethodChannel.Result): Media3VideoPlayer? {
        val id = playerId(call)
        val player = players[id]
        if (player == null) {
            result.error("NO_PLAYER", "视频播放器不存在", null)
            return null
        }
        return player
    }

    companion object {
        const val CHANNEL = "chengyu/media3_player"
        const val METHOD_CREATE = "create"
        const val METHOD_DISPOSE = "dispose"
        const val METHOD_GET_STATE = "getState"
        const val METHOD_PLAY = "play"
        const val METHOD_PAUSE = "pause"
        const val METHOD_SEEK = "seek"
        const val METHOD_SET_SPEED = "setSpeed"
        const val METHOD_SET_VOLUME = "setVolume"
        const val METHOD_SELECT_AUDIO_TRACK = "selectAudioTrack"
        const val METHOD_SELECT_SUBTITLE_TRACK = "selectSubtitleTrack"
        const val METHOD_ADD_SUBTITLE = "addSubtitle"
        const val METHOD_SET_VIDEO_FILTER = "setVideoFilter"
        const val METHOD_SET_EQUALIZER = "setEqualizer"
        const val METHOD_SET_DECODER_PREFERENCE = "setDecoderPreference"
    }
}
