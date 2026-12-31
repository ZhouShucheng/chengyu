package com.chengyu.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/** 通知栏动作到 Flutter 会话的桥接；同一进程内由 BackgroundPlaybackChannel 注册。 */
object PlaybackNotificationBridge {
    @Volatile
    var listener: ((String) -> Unit)? = null

    fun dispatch(action: String) {
        listener?.invoke(action)
    }
}

class MediaPlaybackActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        when (action) {
            MediaPlaybackService.ACTION_PLAY -> PlaybackNotificationBridge.dispatch("play")
            MediaPlaybackService.ACTION_PAUSE -> PlaybackNotificationBridge.dispatch("pause")
            MediaPlaybackService.ACTION_STOP -> {
                PlaybackNotificationBridge.dispatch("stop")
                MediaPlaybackService.stop(context)
            }
        }
    }
}

/**
 * 后台播放前台服务：本身不持有播放器，只负责保活与展示带播放 / 暂停 / 停止
 * 按钮的常驻媒体通知；真正的播放仍由 Flutter 侧 Media3 播放器执行。
 */
class MediaPlaybackService : Service() {
    override fun onCreate() {
        super.onCreate()
        ensureChannel(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START, ACTION_UPDATE, ACTION_PLAY, ACTION_PAUSE -> {
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "正在播放"
                val text = intent.getStringExtra(EXTRA_TEXT) ?: ""
                val playing = intent.getBooleanExtra(EXTRA_PLAYING, true)
                val notification = buildNotification(this, title, text, playing)
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                    } else {
                        0
                    },
                )
            }
            ACTION_STOP -> {
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val CHANNEL_ID = "media_playback"
        const val NOTIFICATION_ID = 43
        const val ACTION_START = "com.chengyu.app.MEDIA_PLAYBACK_START"
        const val ACTION_UPDATE = "com.chengyu.app.MEDIA_PLAYBACK_UPDATE"
        const val ACTION_STOP = "com.chengyu.app.MEDIA_PLAYBACK_STOP"
        const val ACTION_PLAY = "com.chengyu.app.MEDIA_PLAYBACK_PLAY"
        const val ACTION_PAUSE = "com.chengyu.app.MEDIA_PLAYBACK_PAUSE"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val EXTRA_PLAYING = "playing"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java)
            val channel = NotificationChannel(
                CHANNEL_ID,
                "后台播放",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "视频后台播放控制"
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }

        private fun actionIntent(context: Context, action: String): PendingIntent {
            val intent = Intent(context, MediaPlaybackActionReceiver::class.java).apply {
                this.action = action
            }
            return PendingIntent.getBroadcast(
                context,
                action.hashCode(),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        fun buildNotification(
            context: Context,
            title: String,
            text: String,
            playing: Boolean,
        ): Notification {
            ensureChannel(context)
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            val contentIntent = launch?.let {
                PendingIntent.getActivity(
                    context,
                    0,
                    it.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            }
            val builder = Notification.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_download)
                .setContentTitle(title)
                .setContentText(text)
                .setOnlyAlertOnce(true)
                .setOngoing(true)
                .setShowWhen(false)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
            if (contentIntent != null) builder.setContentIntent(contentIntent)
            if (playing) {
                builder.addAction(
                    Notification.Action.Builder(
                        android.R.drawable.ic_media_pause,
                        "暂停",
                        actionIntent(context, ACTION_PAUSE),
                    ).build(),
                )
            } else {
                builder.addAction(
                    Notification.Action.Builder(
                        android.R.drawable.ic_media_play,
                        "播放",
                        actionIntent(context, ACTION_PLAY),
                    ).build(),
                )
            }
            builder.addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_media_pause,
                    "停止",
                    actionIntent(context, ACTION_STOP),
                ).build(),
            )
            return builder.build()
        }

        fun start(
            context: Context,
            title: String,
            text: String,
            playing: Boolean,
        ) {
            send(context, ACTION_START, title, text, playing)
        }

        fun update(
            context: Context,
            title: String,
            text: String,
            playing: Boolean,
        ) {
            send(context, ACTION_UPDATE, title, text, playing)
        }

        private fun send(
            context: Context,
            action: String,
            title: String,
            text: String,
            playing: Boolean,
        ) {
            val intent = Intent(context, MediaPlaybackService::class.java).apply {
                this.action = action
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_TEXT, text)
                putExtra(EXTRA_PLAYING, playing)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Throwable) {
                // 后台启动前台服务被系统限制时静默放弃，不影响当前播放
            }
        }

        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, MediaPlaybackService::class.java))
            } catch (_: Throwable) {
                // 服务已停止时忽略
            }
        }
    }
}
