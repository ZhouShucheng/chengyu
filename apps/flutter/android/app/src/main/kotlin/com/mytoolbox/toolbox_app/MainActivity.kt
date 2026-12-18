package com.mytoolbox.toolbox_app

import android.content.Intent
import android.os.Bundle
import com.mytoolbox.toolbox_app.channels.AppChannel
import com.mytoolbox.toolbox_app.channels.FfmpegChannel
import com.mytoolbox.toolbox_app.channels.FilesChannel
import com.mytoolbox.toolbox_app.channels.NotifyChannel
import com.mytoolbox.toolbox_app.channels.VaultChannel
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

    override fun onCreate(savedInstanceState: Bundle?) {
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
        filesChannel?.acceptShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        filesChannel?.acceptShareIntent(intent)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        filesChannel?.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        filesChannel?.onRequestPermissionsResult(requestCode, grantResults)
    }

    override fun onDestroy() {
        filesChannel?.dispose()
        notifyChannel?.dispose()
        vaultChannel?.dispose()
        ffmpegChannel?.dispose()
        appChannel?.dispose()
        filesChannel = null
        notifyChannel = null
        vaultChannel = null
        ffmpegChannel = null
        appChannel = null
        super.onDestroy()
    }
}
