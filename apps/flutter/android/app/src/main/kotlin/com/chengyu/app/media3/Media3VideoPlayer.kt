package com.chengyu.app.media3

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.text.Spanned
import android.text.style.BackgroundColorSpan
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.text.style.UnderlineSpan
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Effect
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.text.Cue
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.effect.Brightness
import androidx.media3.effect.Contrast
import androidx.media3.effect.HslAdjustment
import androidx.media3.effect.RgbAdjustment
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.exoplayer.video.MediaCodecVideoRenderer
import androidx.media3.exoplayer.video.VideoRendererEventListener
import io.flutter.view.TextureRegistry
import io.flutter.view.TextureRegistry.SurfaceProducer
import java.io.File

/**
 * 单个 Android Media3 视频播放器：外部纹理输出、音轨 / 字幕轨切换、外挂字幕、
 * 画面滤镜、均衡器、解码器偏好与画中画所需的画面状态。
 */
@OptIn(UnstableApi::class)
internal class Media3VideoPlayer(
    private val context: Context,
    textureRegistry: TextureRegistry,
    uriString: String,
    contentType: String,
) : Player.Listener, AnalyticsListener {

    private data class ExternalSubtitle(
        val id: String,
        val uri: Uri,
        val label: String,
        val language: String?,
        val mimeType: String?,
    )

    val textureId: Long
    private val surfaceProducer: SurfaceProducer
    private val mediaUri: Uri
    private val contentType: String
    private var player: ExoPlayer
    private var trackSelector: DefaultTrackSelector

    private var released = false
    private var decoderPreference = DecoderPreference.AUTO
    private var filter = FilterValues()
    private var cues: List<String> = emptyList()
    private var cueDetails: List<Map<String, Any?>> = emptyList()
    private var chapterList: List<ChapterInfo>? = null
    private var decoderName: String = ""
    private var playbackError: PlaybackException? = null

    // 画面滤镜 effect pipeline 只在非原画时启用；直接传 Surface 时必须向 renderer
    // 发送 MSG_SET_VIDEO_OUTPUT_RESOLUTION，否则 Media3 不会把视频帧输出到纹理。
    private var effectsEnabled = false
    private var videoRenderer: MediaCodecVideoRenderer? = null
    private var lastVideoWidth = 0
    private var lastVideoHeight = 0
    private var lastVideoRotation = 0
    private var lastOutputWidth = 0
    private var lastOutputHeight = 0
    private var lastOutputResolution = Size.UNKNOWN

    private val externalSubtitles = mutableListOf<ExternalSubtitle>()
    private var nextExternalId = 1
    private var pendingSubtitleConfigId: String? = null

    // 音轨 / 字幕轨的选择状态跨播放器重建保留（按 Tracks 分组 / 轨下标记录）。
    private var audioAuto = true
    private var audioGroupIndex = -1
    private var audioTrackIndex = -1
    private var subtitleOff = true
    private var subtitleGroupIndex = -1
    private var subtitleTrackIndex = -1

    // 均衡器：按 ExoPlayer 音频会话 ID 挂载 Android Equalizer。
    private var equalizer: android.media.audiofx.Equalizer? = null
    private var equalizerEnabled = false
    private var equalizerBands: List<Float> = List(EqualizerTuning.BAND_COUNT) { 0f }
    private var equalizerSupported = true
    private var audioSessionId = 0

    init {
        this.contentType = contentType
        mediaUri = when (contentType) {
            "file" -> Uri.fromFile(File(uriString))
            else -> Uri.parse(uriString)
        }
        surfaceProducer = textureRegistry.createSurfaceProducer()
        textureId = surfaceProducer.id()
        trackSelector = DefaultTrackSelector(context)
        player = createPlayer()
        surfaceProducer.setCallback(
            object : SurfaceProducer.Callback {
                override fun onSurfaceAvailable() {
                    if (!released) {
                        try {
                            lastOutputResolution = Size.UNKNOWN
                            player.setVideoSurface(surfaceProducer.surface)
                            if (effectsEnabled && lastOutputWidth > 0 && lastOutputHeight > 0) {
                                signalVideoOutputResolution(lastOutputWidth, lastOutputHeight)
                            }
                        } catch (_: Throwable) {
                            // 纹理暂不可用时由下一次 surface 回调重试
                        }
                    }
                }

                override fun onSurfaceCleanup() {
                    if (!released) {
                        try {
                            lastOutputResolution = Size.UNKNOWN
                            player.setVideoSurface(null)
                        } catch (_: Throwable) {
                            // 释放阶段忽略
                        }
                    }
                }
            },
        )
        player.setVideoSurface(surfaceProducer.surface)
        player.setMediaItem(buildMediaItem(), false)
        player.prepare()
    }

    private fun buildCodecSelector(preference: DecoderPreference): MediaCodecSelector =
        when (preference) {
            DecoderPreference.SOFTWARE -> MediaCodecSelector.PREFER_SOFTWARE
            DecoderPreference.HARDWARE -> MediaCodecSelector { mimeType, secure, tunneled ->
                val all = MediaCodecSelector.DEFAULT.getDecoderInfos(mimeType, secure, tunneled)
                if (mimeType.startsWith("video/")) {
                    val hardware = all.filter {
                        it.hardwareAccelerated && !it.softwareOnly
                    }
                    if (hardware.isNotEmpty()) hardware else all
                } else {
                    all
                }
            }
            DecoderPreference.AUTO -> MediaCodecSelector.DEFAULT
        }

    private fun buildMediaSourceFactory(): DefaultMediaSourceFactory {
        val factory = DefaultMediaSourceFactory(context)
        if (contentType.startsWith("remote")) {
            val httpFactory = DefaultHttpDataSource.Factory()
                .setAllowCrossProtocolRedirects(true)
                .setConnectTimeoutMs(15_000)
                .setReadTimeoutMs(20_000)
            factory.setDataSourceFactory(
                DefaultDataSource.Factory(context, httpFactory),
            )
        }
        return factory
    }

    private fun buildRenderersFactory(): DefaultRenderersFactory {
        val selector = buildCodecSelector(decoderPreference)
        val factory = object : DefaultRenderersFactory(context) {
            override fun buildVideoRenderers(
                context: Context,
                extensionRendererMode: Int,
                mediaCodecSelector: MediaCodecSelector,
                enableDecoderFallback: Boolean,
                eventHandler: Handler,
                eventListener: VideoRendererEventListener,
                allowedVideoJoiningTimeMs: Long,
                out: ArrayList<Renderer>,
            ) {
                super.buildVideoRenderers(
                    context,
                    extensionRendererMode,
                    mediaCodecSelector,
                    enableDecoderFallback,
                    eventHandler,
                    eventListener,
                    allowedVideoJoiningTimeMs,
                    out,
                )
                for (index in out.indices.reversed()) {
                    val renderer = out[index]
                    if (renderer is MediaCodecVideoRenderer) {
                        videoRenderer = renderer
                        break
                    }
                }
            }
        }
        factory.setEnableDecoderFallback(true)
        factory.setMediaCodecSelector(selector)
        return factory
    }

    private fun createPlayer(): ExoPlayer {
        videoRenderer = null
        lastOutputResolution = Size.UNKNOWN
        effectsEnabled = !filter.isIdentity
        val renderers = buildRenderersFactory()
        trackSelector.setParameters(
            trackSelector.buildUponParameters()
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                .build(),
        )
        val created = ExoPlayer.Builder(context, renderers)
            .setTrackSelector(trackSelector)
            .setMediaSourceFactory(buildMediaSourceFactory())
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                    .build(),
                true,
            )
            .build()
        // 仅非原画滤镜启用 effect pipeline；若启用，必须在 prepare 前调用
        // setVideoEffects 建立管线，之后可在线切换滤镜。
        if (effectsEnabled) {
            created.setVideoEffects(effectsFor(filter))
        }
        created.addListener(this)
        created.addAnalyticsListener(this)
        return created
    }

    private fun effectsFor(values: FilterValues): List<Effect> {
        val effects = ArrayList<Effect>()
        if (kotlin.math.abs(values.brightness) >= 0.001f) {
            effects.add(Brightness(values.brightness))
        }
        if (kotlin.math.abs(values.contrast) >= 0.001f) {
            effects.add(Contrast(values.contrast))
        }
        if (kotlin.math.abs(values.saturation) >= 0.001f ||
            kotlin.math.abs(values.hue) >= 0.001f
        ) {
            effects.add(
                HslAdjustment.Builder()
                    .adjustSaturation(values.saturation * 100f)
                    .adjustHue(values.hue * 180f)
                    .build(),
            )
        }
        if (kotlin.math.abs(values.gamma) >= 0.001f) {
            val scale = (1f + values.gamma * 0.5f).coerceIn(0.25f, 2f)
            effects.add(
                RgbAdjustment.Builder()
                    .setRedScale(scale)
                    .setGreenScale(scale)
                    .setBlueScale(scale)
                    .build(),
            )
        }
        if (values.sharpen >= 0.001f) {
            try {
                effects.add(SharpenConvolution(values.sharpen.coerceIn(0f, 0.6f)))
            } catch (_: Throwable) {
                // 个别设备不支持自定义卷积时忽略锐化
            }
        }
        return effects
    }

    private fun buildMediaItem(): MediaItem {
        val builder = MediaItem.Builder().setUri(mediaUri)
        when (contentType) {
            "remoteDash" -> builder.setMimeType(MimeTypes.APPLICATION_MPD)
            "remoteHls" -> builder.setMimeType(MimeTypes.APPLICATION_M3U8)
        }
        if (externalSubtitles.isNotEmpty()) {
            builder.setSubtitleConfigurations(
                externalSubtitles.map { subtitle ->
                    MediaItem.SubtitleConfiguration.Builder(subtitle.uri)
                        .setMimeType(subtitle.mimeType)
                        .setLanguage(subtitle.language)
                        .setLabel(subtitle.label)
                        .setId(subtitle.id)
                        .build()
                },
            )
        }
        return builder.build()
    }

    private fun reloadMediaItem() {
        val position = player.currentPosition.coerceAtLeast(0L)
        val wasPlaying = player.playWhenReady
        cues = emptyList()
        cueDetails = emptyList()
        player.setMediaItem(buildMediaItem(), false)
        player.seekTo(position)
        player.playWhenReady = wasPlaying
        player.prepare()
    }

    fun play() {
        player.play()
    }

    fun pause() {
        player.pause()
    }

    fun seek(positionMs: Long) {
        player.seekTo(positionMs.coerceAtLeast(0L))
    }

    fun setSpeed(speed: Double) {
        val value = speed.toFloat().coerceIn(0.25f, 4f)
        player.playbackParameters = PlaybackParameters(value)
    }

    fun setVolume(volume: Double) {
        player.volume = volume.toFloat().coerceIn(0f, 1f)
    }

    fun selectAudioTrack(id: String?) {
        if (id == null) {
            audioAuto = true
            audioGroupIndex = -1
            audioTrackIndex = -1
            trackSelector.setParameters(
                trackSelector.buildUponParameters()
                    .clearOverridesOfType(C.TRACK_TYPE_AUDIO)
                    .build(),
            )
            return
        }
        val parsed = parseTrackId(id, "audio") ?: return
        val groups = player.currentTracks.groups
        val group = groups.getOrNull(parsed.first) ?: return
        if (group.type != C.TRACK_TYPE_AUDIO || parsed.second >= group.length) return
        audioAuto = false
        audioGroupIndex = parsed.first
        audioTrackIndex = parsed.second
        applyPendingSelections()
    }

    fun selectSubtitleTrack(id: String?) {
        if (id == null) {
            subtitleOff = true
            subtitleGroupIndex = -1
            subtitleTrackIndex = -1
            pendingSubtitleConfigId = null
            trackSelector.setParameters(
                trackSelector.buildUponParameters()
                    .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                    .build(),
            )
            return
        }
        val parsed = parseTrackId(id, "text") ?: return
        val groups = player.currentTracks.groups
        val group = groups.getOrNull(parsed.first) ?: return
        if (group.type != C.TRACK_TYPE_TEXT || parsed.second >= group.length) return
        subtitleOff = false
        subtitleGroupIndex = parsed.first
        subtitleTrackIndex = parsed.second
        applyPendingSelections()
    }

    fun addSubtitle(
        path: String,
        label: String,
        language: String?,
        mimeType: String?,
    ): String {
        val uri = if (path.startsWith("content://") || path.startsWith("file://")) {
            Uri.parse(path)
        } else {
            Uri.fromFile(File(path))
        }
        val id = "external:${nextExternalId++}"
        externalSubtitles.add(
            ExternalSubtitle(
                id = id,
                uri = uri,
                label = label.ifBlank { "外挂字幕" },
                language = language?.ifBlank { null },
                mimeType = mimeType?.ifBlank { null },
            ),
        )
        pendingSubtitleConfigId = id
        reloadMediaItem()
        return id
    }

    fun setVideoFilter(values: FilterValues) {
        val wasEnabled = effectsEnabled
        val nextEnabled = !values.isIdentity
        filter = values
        if (wasEnabled != nextEnabled) {
            // 原画与滤镜态之间切换需要建立或关闭 effect pipeline；重建并保留进度与状态。
            rebuildPlayer()
            return
        }
        if (!nextEnabled) return
        try {
            player.setVideoEffects(effectsFor(filter))
        } catch (_: Throwable) {
            // 个别设备 GPU 管线初始化失败时保持原画面，不中断播放
        }
    }

    fun setEqualizer(enabled: Boolean, rawBands: List<Double>) {
        equalizerEnabled = enabled
        equalizerBands = EqualizerTuning.clampBandGains(rawBands)
        if (enabled) {
            if (equalizer == null) createEqualizer()
            equalizer?.let { applyEqualizerBands(it) }
        } else {
            releaseEqualizer()
        }
    }

    fun setDecoderPreference(preference: DecoderPreference) {
        if (decoderPreference == preference) return
        decoderPreference = preference
        rebuildPlayer()
    }

    private fun rebuildPlayer() {
        val old = player
        val position = old.currentPosition.coerceAtLeast(0L)
        val wasPlaying = old.playWhenReady
        val oldSpeed = old.playbackParameters.speed
        val oldVolume = old.volume
        try {
            old.removeListener(this)
            old.removeAnalyticsListener(this)
            old.release()
        } catch (_: Throwable) {
            // 重建时旧播放器释放失败不影响新实例
        }
        releaseEqualizer()
        cues = emptyList()
        cueDetails = emptyList()
        decoderName = ""
        playbackError = null
        audioSessionId = 0
        trackSelector = DefaultTrackSelector(context)
        if (!filter.isIdentity && lastOutputWidth > 0 && lastOutputHeight > 0) {
            // 新播放器会建立 effect pipeline；先把 Flutter 纹理换成与视频一致的尺寸。
            ensureSurfaceSize(lastOutputWidth, lastOutputHeight)
        }
        player = createPlayer()
        player.setVideoSurface(surfaceProducer.surface)
        player.setVolume(oldVolume)
        player.playbackParameters = PlaybackParameters(oldSpeed)
        player.setMediaItem(buildMediaItem(), false)
        player.seekTo(position)
        player.playWhenReady = wasPlaying
        player.prepare()
        if (effectsEnabled && lastOutputWidth > 0 && lastOutputHeight > 0) {
            signalVideoOutputResolution(lastOutputWidth, lastOutputHeight)
        }
    }

    /**
     * 返回给 Flutter 的显示宽高与需施加的顺时针旋转角度。
     *
     * `VideoSize` 已包含 Media3 的旋转宽高交换；这里与 video_player_android 保持一致，
     * 不再二次交换宽高，直接输出时旋转交给 Dart 侧 `RotatedBox` 处理。
     */
    private fun displayVideoSize(size: VideoSize = player.videoSize): VideoDisplaySize {
        val rotation = try {
            player.videoFormat?.rotationDegrees ?: 0
        } catch (_: Throwable) {
            0
        }
        return Media3VideoSizing.fromVideoSize(
            width = size.width,
            height = size.height,
            pixelWidthHeightRatio = size.pixelWidthHeightRatio,
            rotationDegrees = rotation,
            handlesCropAndRotation = surfaceProducer.handlesCropAndRotation(),
            effectsEnabled = effectsEnabled,
        )
    }

    private fun formatDisplaySize(format: Format): VideoDisplaySize =
        Media3VideoSizing.fromFormat(
            width = format.width,
            height = format.height,
            pixelWidthHeightRatio = format.pixelWidthHeightRatio,
            rotationDegrees = format.rotationDegrees,
            handlesCropAndRotation = surfaceProducer.handlesCropAndRotation(),
            effectsEnabled = effectsEnabled,
        )

    /**
     * Effect pipeline 通过 EGL 输出到 Flutter 的 ImageReader Surface；必须让 Surface
     * 尺寸与视频一致，否则默认 1×1 纹理上只能得到黑屏或裁剪画面。
     */
    private fun ensureSurfaceSize(width: Int, height: Int): Boolean {
        if (width <= 0 || height <= 0) return false
        if (surfaceProducer.width == width && surfaceProducer.height == height) return false
        return try {
            surfaceProducer.setSize(width, height)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun updateEffectSurface(width: Int, height: Int) {
        if (!effectsEnabled || width <= 0 || height <= 0) return
        if (ensureSurfaceSize(width, height)) {
            try {
                // setSize 会生成新的 Surface；先清掉旧的分辨率标记，确保随后重新通知
                // renderer 把 effect pipeline 输出绑定到新 Surface。
                lastOutputResolution = Size.UNKNOWN
                player.setVideoSurface(surfaceProducer.surface)
            } catch (_: Throwable) {
                // 绑定失败时仍尝试发送分辨率，由后续格式回调再次重试
            }
        }
        signalVideoOutputResolution(width, height)
    }

    private fun signalVideoOutputResolution(width: Int, height: Int) {
        if (!effectsEnabled || width <= 0 || height <= 0) return
        val renderer = videoRenderer ?: return
        val size = Size(width, height)
        if (size == lastOutputResolution) return
        try {
            player.createMessage(renderer)
                .setType(Renderer.MSG_SET_VIDEO_OUTPUT_RESOLUTION)
                .setPayload(size)
                .send()
            lastOutputResolution = size
        } catch (_: Throwable) {
            // 输出分辨率通知失败时忽略，下一帧尺寸变化会再次尝试
        }
    }

    fun state(): Map<String, Any?> {
        var display = displayVideoSize()
        if (display.width <= 0 || display.height <= 0) {
            val rotation = if (effectsEnabled) 0 else lastVideoRotation
            display = VideoDisplaySize(lastVideoWidth, lastVideoHeight, rotation)
        }
        val width = display.width
        val height = display.height
        val rotation = display.rotationDegrees
        val size = player.videoSize
        val durationMs = if (player.duration == C.TIME_UNSET) {
            0L
        } else {
            player.duration.coerceAtLeast(0L)
        }
        val positionMs = player.currentPosition.coerceAtLeast(0L)
        val bufferedMs = if (player.bufferedPosition == C.TIME_UNSET) {
            0L
        } else {
            player.bufferedPosition.coerceAtLeast(0L)
        }
        val initialized = player.playbackState == Player.STATE_READY ||
            player.playbackState == Player.STATE_ENDED ||
            (size.width > 0 && size.height > 0)
        val error = playbackError
        return mapOf(
            "initialized" to initialized,
            "playing" to player.isPlaying,
            "playWhenReady" to player.playWhenReady,
            "buffering" to (player.playbackState == Player.STATE_BUFFERING),
            "completed" to (player.playbackState == Player.STATE_ENDED),
            "positionMs" to positionMs,
            "durationMs" to durationMs,
            "bufferedEndMs" to bufferedMs,
            "speed" to player.playbackParameters.speed.toDouble(),
            "volume" to player.volume.toDouble(),
            "width" to width,
            "height" to height,
            "rotationDegrees" to rotation,
            "decoderName" to decoderName,
            "equalizerSupported" to equalizerSupported,
            "audioTracks" to buildAudioTracks(),
            "subtitleTracks" to buildSubtitleTracks(),
            "cues" to cues,
            "cueDetails" to cueDetails,
            "chapters" to chapters().map {
                mapOf(
                    "title" to it.title,
                    "startMs" to it.startMs,
                    "endMs" to it.endMs,
                )
            },
            "error" to error?.let {
                mapOf(
                    "code" to it.errorCode.toString(),
                    "message" to (it.message ?: ""),
                )
            },
        )
    }

    private fun chapters(): List<ChapterInfo> {
        val cached = chapterList
        if (cached != null) return cached
        val parsed = if (contentType == "file" || contentType == "content") {
            try {
                ChapterParser.parse(context, mediaUri)
            } catch (_: Throwable) {
                emptyList()
            }
        } else {
            emptyList()
        }
        chapterList = parsed
        return parsed
    }

    private fun buildAudioTracks(): List<Map<String, Any?>> {
        val result = mutableListOf<Map<String, Any?>>()
        val groups = player.currentTracks.groups
        groups.forEachIndexed { groupIndex, group ->
            if (group.type != C.TRACK_TYPE_AUDIO) return@forEachIndexed
            for (trackIndex in 0 until group.length) {
                val format = group.getTrackFormat(trackIndex)
                val label = audioTrackLabel(format, result.size)
                result.add(
                    mapOf(
                        "id" to "audio:$groupIndex:$trackIndex",
                        "label" to label,
                        "language" to (format.language ?: ""),
                        "codec" to (format.codecs ?: format.sampleMimeType ?: ""),
                        "channels" to if (format.channelCount != Format.NO_VALUE) {
                            format.channelCount
                        } else {
                            0
                        },
                        "selected" to (group.isSelected && group.isTrackSelected(trackIndex)),
                    ),
                )
            }
        }
        return result
    }

    private fun buildSubtitleTracks(): List<Map<String, Any?>> {
        val result = mutableListOf<Map<String, Any?>>()
        val groups = player.currentTracks.groups
        groups.forEachIndexed { groupIndex, group ->
            if (group.type != C.TRACK_TYPE_TEXT) return@forEachIndexed
            for (trackIndex in 0 until group.length) {
                val format = group.getTrackFormat(trackIndex)
                val formatId = format.id
                val externalSubtitle = externalSubtitles.firstOrNull { it.id == formatId }
                val isExternal = externalSubtitle != null ||
                    (formatId != null && formatId.startsWith("external:"))
                val label = externalSubtitle?.label?.takeIf { it.isNotBlank() }
                    ?: format.label?.takeIf { it.isNotBlank() }
                    ?: format.language?.takeIf { it.isNotBlank() }
                    ?: "字幕 ${result.size + 1}"
                result.add(
                    mapOf(
                        "id" to "text:$groupIndex:$trackIndex",
                        "label" to label,
                        "language" to (format.language ?: ""),
                        "external" to isExternal,
                        "selected" to (group.isSelected && group.isTrackSelected(trackIndex)),
                    ),
                )
            }
        }
        return result
    }

    private fun audioTrackLabel(format: Format, index: Int): String {
        format.label?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
        format.language?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
        return "音轨 ${index + 1}"
    }

    private fun parseTrackId(raw: String, expectedType: String): Pair<Int, Int>? {
        val parts = raw.split(':')
        if (parts.size != 3 || parts[0] != expectedType) return null
        val group = parts[1].toIntOrNull() ?: return null
        val track = parts[2].toIntOrNull() ?: return null
        if (group < 0 || track < 0) return null
        return Pair(group, track)
    }

    private fun applyPendingSelections() {
        val groups = player.currentTracks.groups
        if (!audioAuto && audioGroupIndex >= 0 && audioTrackIndex >= 0) {
            val group = groups.getOrNull(audioGroupIndex)
            if (group != null &&
                group.type == C.TRACK_TYPE_AUDIO &&
                audioTrackIndex < group.length &&
                !group.isTrackSelected(audioTrackIndex)
            ) {
                trackSelector.setParameters(
                    trackSelector.buildUponParameters()
                        .setOverrideForType(
                            TrackSelectionOverride(group.mediaTrackGroup, audioTrackIndex),
                        )
                        .build(),
                )
            }
        }
        if (!subtitleOff && subtitleGroupIndex >= 0 && subtitleTrackIndex >= 0) {
            val group = groups.getOrNull(subtitleGroupIndex)
            if (group != null &&
                group.type == C.TRACK_TYPE_TEXT &&
                subtitleTrackIndex < group.length &&
                !group.isTrackSelected(subtitleTrackIndex)
            ) {
                trackSelector.setParameters(
                    trackSelector.buildUponParameters()
                        .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                        .setOverrideForType(
                            TrackSelectionOverride(group.mediaTrackGroup, subtitleTrackIndex),
                        )
                        .build(),
                )
            }
        }
    }

    private fun createEqualizer() {
        if (audioSessionId <= 0) return
        try {
            val equalizer = android.media.audiofx.Equalizer(0, audioSessionId)
            equalizer.setEnabled(true)
            this.equalizer = equalizer
            equalizerSupported = true
            applyEqualizerBands(equalizer)
        } catch (_: Throwable) {
            equalizerSupported = false
            equalizer = null
        }
    }

    private fun applyEqualizerBands(equalizer: android.media.audiofx.Equalizer) {
        try {
            val bandCount = equalizer.getNumberOfBands().toInt()
            if (bandCount <= 0) return
            val range = equalizer.getBandLevelRange()
            if (range.size < 2) return
            val minLevel = range[0]
            val maxLevel = range[1]
            for (band in 0 until bandCount) {
                val centerHz = try {
                    equalizer.getCenterFreq(band.toShort()) / 1000
                } catch (_: Throwable) {
                    0
                }
                val gainIndex = EqualizerTuning.bandIndexForCenterHz(centerHz)
                val gain = equalizerBands.getOrElse(gainIndex) { 0f }
                val level = EqualizerTuning.bandLevelForGain(gain, minLevel, maxLevel)
                try {
                    equalizer.setBandLevel(band.toShort(), level)
                } catch (_: Throwable) {
                    // 单频段设置失败继续保持其它频段
                }
            }
        } catch (_: Throwable) {
            // 设备均衡器异常时不影响主播放
        }
    }

    private fun releaseEqualizer() {
        try {
            equalizer?.setEnabled(false)
            equalizer?.release()
        } catch (_: Throwable) {
            // 忽略释放异常
        }
        equalizer = null
    }

    fun release() {
        if (released) return
        released = true
        try {
            player.removeListener(this)
            player.removeAnalyticsListener(this)
            player.release()
        } catch (_: Throwable) {
            // 忽略释放异常
        }
        releaseEqualizer()
        try {
            surfaceProducer.setCallback(null)
        } catch (_: Throwable) {
            // 忽略纹理回调清理异常
        }
        try {
            surfaceProducer.release()
        } catch (_: Throwable) {
            // 忽略纹理释放异常
        }
    }

    override fun onTracksChanged(tracks: Tracks) {
        val pending = pendingSubtitleConfigId
        if (pending != null) {
            outer@ for (groupIndex in tracks.groups.indices) {
                val group = tracks.groups[groupIndex]
                if (group.type != C.TRACK_TYPE_TEXT) continue
                for (trackIndex in 0 until group.length) {
                    if (group.getTrackFormat(trackIndex).id == pending) {
                        pendingSubtitleConfigId = null
                        subtitleOff = false
                        subtitleGroupIndex = groupIndex
                        subtitleTrackIndex = trackIndex
                        break@outer
                    }
                }
            }
        }
        applyPendingSelections()
    }

    override fun onCues(cueGroup: CueGroup) {
        val texts = mutableListOf<String>()
        val details = mutableListOf<Map<String, Any?>>()
        for (cue in cueGroup.cues) {
            val detail = cueDetail(cue) ?: continue
            val text = detail["text"] as? String ?: continue
            texts.add(text)
            details.add(detail)
        }
        cues = texts
        cueDetails = details
    }

    private fun cueDetail(cue: Cue): Map<String, Any?>? {
        val text = cue.text?.toString()?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        var foreground: Int? = null
        var background: Int? = null
        var bold = false
        var italic = false
        var underline = false
        val raw = cue.text
        if (raw is Spanned) {
            val spans = raw.getSpans(0, raw.length, Any::class.java)
            for (span in spans) {
                when (span) {
                    is ForegroundColorSpan -> foreground = span.foregroundColor
                    is BackgroundColorSpan -> background = span.backgroundColor
                    is UnderlineSpan -> underline = true
                    is StyleSpan -> when (span.style) {
                        android.graphics.Typeface.BOLD,
                        android.graphics.Typeface.BOLD_ITALIC -> bold = true
                    }
                }
                if (span is StyleSpan &&
                    (span.style == android.graphics.Typeface.ITALIC ||
                        span.style == android.graphics.Typeface.BOLD_ITALIC)
                ) {
                    italic = true
                }
            }
        }
        val detail = mutableMapOf<String, Any?>("text" to text)
        if (foreground != null) detail["foregroundColor"] = foreground
        if (background != null) detail["backgroundColor"] = background
        if (bold) detail["bold"] = true
        if (italic) detail["italic"] = true
        if (underline) detail["underline"] = true
        return detail
    }

    override fun onVideoSizeChanged(videoSize: VideoSize) {
        val display = displayVideoSize(videoSize)
        if (display.width <= 0 || display.height <= 0) return
        lastVideoWidth = display.width
        lastVideoHeight = display.height
        lastVideoRotation = display.rotationDegrees
        lastOutputWidth = display.width
        lastOutputHeight = display.height
    }

    override fun onVideoInputFormatChanged(
        eventTime: AnalyticsListener.EventTime,
        format: Format,
        decoderReuseEvaluation: DecoderReuseEvaluation?,
    ) {
        if (released) return
        val display = formatDisplaySize(format)
        if (display.width <= 0 || display.height <= 0) return
        lastVideoWidth = display.width
        lastVideoHeight = display.height
        lastVideoRotation = display.rotationDegrees
        lastOutputWidth = display.width
        lastOutputHeight = display.height
        if (effectsEnabled) {
            // effect pipeline 启用后 ExoPlayer 不再回调 onVideoSizeChanged；
            // 必须用输入格式尺寸更新纹理 / 通知输出分辨率，否则画面不会输出。
            updateEffectSurface(display.width, display.height)
        }
    }

    override fun onPlayerError(error: PlaybackException) {
        playbackError = error
    }

    override fun onAudioSessionIdChanged(eventTime: AnalyticsListener.EventTime, audioSessionId: Int) {
        if (audioSessionId <= 0) return
        this.audioSessionId = audioSessionId
        if (equalizerEnabled) {
            releaseEqualizer()
            createEqualizer()
        }
    }

    override fun onVideoDecoderInitialized(
        eventTime: AnalyticsListener.EventTime,
        decoderName: String,
        initializedTimestampMs: Long,
        initializationDurationMs: Long,
    ) {
        this.decoderName = decoderName
    }
}
