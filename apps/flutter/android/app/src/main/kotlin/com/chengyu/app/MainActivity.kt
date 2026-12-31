package com.chengyu.app

import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import com.chengyu.app.channels.AppChannel
import com.chengyu.app.channels.BackgroundPlaybackChannel
import com.chengyu.app.network.LoopbackProxySelector
import com.chengyu.app.channels.FfmpegChannel
import com.chengyu.app.channels.FilesChannel
import com.chengyu.app.channels.Media3PlayerChannel
import com.chengyu.app.channels.MusicLibraryChannel
import com.chengyu.app.channels.NetworkProxyChannel
import com.chengyu.app.channels.NotifyChannel
import com.chengyu.app.channels.PlayerSystemChannel
import com.chengyu.app.channels.ShareChannel
import com.chengyu.app.channels.TextCodecChannel
import com.chengyu.app.channels.VaultChannel
import com.chengyu.app.channels.VideoFrameChannel
import com.chengyu.app.channels.VideoLibraryChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * 只负责生命周期与通道注册；各平台通道的实现与纯路径策略分别放在
 * `channels/` 与 `storage/` 下，Activity / 权限回调转发给对应的通道。
 */
class MainActivity : FlutterActivity() {
    private var filesChannel: FilesChannel? = null
    private var notifyChannel: NotifyChannel? = null
    private var vaultChannel: VaultChannel? = null
    private var ffmpegChannel: FfmpegChannel? = null
    private var appChannel: AppChannel? = null
    private var videoLibraryChannel: VideoLibraryChannel? = null
    private var videoFrameChannel: VideoFrameChannel? = null
    private var musicLibraryChannel: MusicLibraryChannel? = null
    private var playerSystemChannel: PlayerSystemChannel? = null
    private var media3PlayerChannel: Media3PlayerChannel? = null
    private var backgroundPlaybackChannel: BackgroundPlaybackChannel? = null
    private var shareChannel: ShareChannel? = null
    private var textCodecChannel: TextCodecChannel? = null
    private var networkProxyChannel: NetworkProxyChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        LoopbackProxySelector.install()
        super.onCreate(savedInstanceState)
        notifyChannel?.requestNotificationPermission()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        filesChannel = FilesChannel(this).also { it.register(messenger) }
        notifyChannel = NotifyChannel(this).also { it.register(messenger) }
        vaultChannel = VaultChannel(this).also { it.register(messenger) }
        ffmpegChannel = FfmpegChannel(this).also { it.register(messenger) }
        appChannel = AppChannel(this).also { it.register(messenger) }
        videoLibraryChannel = VideoLibraryChannel(this).also { it.register(messenger) }
        videoFrameChannel = VideoFrameChannel(this).also { it.register(messenger) }
        musicLibraryChannel = MusicLibraryChannel(this).also { it.register(messenger) }
        playerSystemChannel = PlayerSystemChannel(this).also { it.register(messenger) }
        media3PlayerChannel = Media3PlayerChannel(
            applicationContext,
            flutterEngine.renderer,
            messenger,
        ).also { it.register() }
        backgroundPlaybackChannel = BackgroundPlaybackChannel(applicationContext).also {
            it.register(messenger)
        }
        shareChannel = ShareChannel(this).also { it.register(messenger) }
        textCodecChannel = TextCodecChannel().also { it.register(messenger) }
        networkProxyChannel = NetworkProxyChannel(this).also { it.register(messenger) }
        filesChannel?.acceptShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        filesChannel?.acceptShareIntent(intent)
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        playerSystemChannel?.notifyPictureInPictureChanged(isInPictureInPictureMode)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (musicLibraryChannel?.onActivityResult(requestCode, resultCode, data) == true) return
        filesChannel?.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (musicLibraryChannel?.onRequestPermissionsResult(requestCode) == true) return
        if (videoLibraryChannel?.onRequestPermissionsResult(requestCode) == true) return
        filesChannel?.onRequestPermissionsResult(requestCode, grantResults)
    }

    override fun onDestroy() {
        filesChannel?.dispose()
        notifyChannel?.dispose()
        vaultChannel?.dispose()
        ffmpegChannel?.dispose()
        appChannel?.dispose()
        videoLibraryChannel?.dispose()
        videoFrameChannel?.dispose()
        musicLibraryChannel?.dispose()
        playerSystemChannel?.dispose()
        media3PlayerChannel?.dispose()
        backgroundPlaybackChannel?.dispose()
        textCodecChannel?.dispose()
        networkProxyChannel?.dispose()
        filesChannel = null
        notifyChannel = null
        vaultChannel = null
        ffmpegChannel = null
        appChannel = null
        videoLibraryChannel = null
        videoFrameChannel = null
        musicLibraryChannel = null
        playerSystemChannel = null
        media3PlayerChannel = null
        backgroundPlaybackChannel = null
        textCodecChannel = null
        networkProxyChannel = null
        super.onDestroy()
    }
}
