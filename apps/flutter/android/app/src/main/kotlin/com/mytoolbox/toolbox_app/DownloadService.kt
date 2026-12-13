package com.mytoolbox.toolbox_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * 单条下载通知 + 前台服务。
 *
 * 任务队列并发固定为 1，所以只维护一个通知；Dart 侧按 start / update /
 * finish / stop 驱动。前台服务本身不做下载，只负责让系统别把进程回收，
 * 真正的下载仍在 Flutter 引擎里跑。
 */
object DownloadNotifications {
    const val CHANNEL_ID = "downloads"
    const val NOTIFICATION_ID = 42

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val channel = NotificationChannel(
            CHANNEL_ID,
            "下载",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "媒体下载进度与完成提醒"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    fun contentIntent(context: Context): PendingIntent {
        val intent = Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun build(
        context: Context,
        title: String,
        text: String,
        progress: Double,
        ongoing: Boolean,
        color: Int? = null
    ): Notification {
        ensureChannel(context)
        val percent = (progress.coerceIn(0.0, 1.0) * 100).toInt()
        val builder = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_download)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(contentIntent(context))
            .setOnlyAlertOnce(true)
            .setOngoing(ongoing)
            .setShowWhen(false)
        // 主题强调色；系统会用它给通知着色。
        if (color != null) builder.setColor(color)
        if (ongoing) {
            builder.setProgress(100, percent, false)
        } else {
            builder.setAutoCancel(true)
        }
        return builder.build()
    }
}

class DownloadService : Service() {
    override fun onCreate() {
        super.onCreate()
        DownloadNotifications.ensureChannel(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                val notification = DownloadNotifications.build(
                    this,
                    intent.getStringExtra(EXTRA_TITLE) ?: "下载",
                    intent.getStringExtra(EXTRA_TEXT) ?: "正在下载",
                    intent.getDoubleExtra(EXTRA_PROGRESS, 0.0),
                    true,
                    if (intent.hasExtra(EXTRA_COLOR)) {
                        intent.getIntExtra(EXTRA_COLOR, 0)
                    } else {
                        null
                    }
                )
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        DownloadNotifications.NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                    )
                } else {
                    startForeground(DownloadNotifications.NOTIFICATION_ID, notification)
                }
            }
            ACTION_STOP -> {
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
            else -> Unit
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        private const val ACTION_START = "com.mytoolbox.toolbox_app.DOWNLOAD_START"
        private const val ACTION_STOP = "com.mytoolbox.toolbox_app.DOWNLOAD_STOP"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val EXTRA_PROGRESS = "progress"
        private const val EXTRA_COLOR = "color"

        fun start(
            context: Context,
            title: String,
            text: String,
            progress: Double,
            color: Int? = null
        ) {
            val intent = Intent(context, DownloadService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_TEXT, text)
                putExtra(EXTRA_PROGRESS, progress)
                if (color != null) putExtra(EXTRA_COLOR, color)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            // 不 startService：从后台启动服务受限，直接停止已在运行的服务。
            context.stopService(Intent(context, DownloadService::class.java))
        }
    }
}

/** 更新 / 结束通知；服务已停止时也能安全调用。 */
object DownloadNotifierBridge {
    fun update(
        context: Context,
        title: String,
        text: String,
        progress: Double,
        color: Int? = null
    ) {
        DownloadNotifications.ensureChannel(context)
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.notify(
            DownloadNotifications.NOTIFICATION_ID,
            DownloadNotifications.build(context, title, text, progress, true, color)
        )
    }

    fun finish(
        context: Context,
        title: String,
        text: String,
        ok: Boolean,
        color: Int? = null
    ) {
        DownloadNotifications.ensureChannel(context)
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.notify(
            DownloadNotifications.NOTIFICATION_ID,
            DownloadNotifications.build(context, title, text, 1.0, false, color)
        )
        // 保留完成通知，只把前台服务与进程保活解除。
        DownloadService.stop(context)
    }

    fun openDownloads(context: Context) {
        try {
            context.startActivity(
                Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (_: Exception) {
            // 没有下载界面时忽略
        }
    }
}