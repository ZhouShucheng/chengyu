package com.chengyu.app.channels

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * `chengyu/video_library`：读取 Android 系统媒体库里的本地视频、缩略图与读取权限。
 * 只读，不删除、不修改文件；结果里只给相对目录，不暴露绝对路径。
 */
class VideoLibraryChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var pendingPermission: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        channel = null
        pendingPermission = null
        executor.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            METHOD_STATUS -> result.success(permissionState())
            METHOD_REQUEST_PERMISSION -> requestPermission(result)
            METHOD_OPEN_SETTINGS -> openSettings(result)
            METHOD_LIST_VIDEOS -> listVideos(result)
            METHOD_LOAD_THUMBNAIL -> loadThumbnail(call, result)
            else -> result.notImplemented()
        }
    }

    private fun hasPermission(permission: String): Boolean =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun permissionState(): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (hasPermission(Manifest.permission.READ_MEDIA_VIDEO)) return "granted"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
                hasPermission(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
            ) {
                return "limited"
            }
            return "denied"
        }
        return if (hasPermission(Manifest.permission.READ_EXTERNAL_STORAGE)) "granted" else "denied"
    }

    private fun requestedPermissions(): Array<String> =
        when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE -> arrayOf(
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED,
            )
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ->
                arrayOf(Manifest.permission.READ_MEDIA_VIDEO)
            else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }

    private fun requestPermission(result: MethodChannel.Result) {
        val state = permissionState()
        if (state == "granted" ||
            (state == "limited" && Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
        ) {
            result.success(state)
            return
        }
        if (pendingPermission != null) {
            result.error("BUSY", "正在等待权限结果", null)
            return
        }
        pendingPermission = result
        activity.requestPermissions(requestedPermissions(), REQUEST_VIDEO_PERMISSION)
    }

    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST_VIDEO_PERMISSION) return false
        val result = pendingPermission
        pendingPermission = null
        result?.success(permissionState())
        return true
    }

    private fun openSettings(result: MethodChannel.Result) {
        try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:${activity.packageName}"),
            )
            activity.startActivity(intent)
            result.success(null)
        } catch (error: Exception) {
            result.error("SETTINGS_FAILED", error.message ?: "无法打开设置", null)
        }
    }

    private fun listVideos(result: MethodChannel.Result) {
        if (permissionState() == "denied") {
            result.success(emptyList<Map<String, Any>>())
            return
        }
        executor.execute {
            val videos = ArrayList<Map<String, Any>>()
            try {
                val collection = MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                val projection = arrayOf(
                    MediaStore.Video.Media._ID,
                    MediaStore.Video.Media.DISPLAY_NAME,
                    MediaStore.Video.Media.DURATION,
                    MediaStore.Video.Media.SIZE,
                    MediaStore.Video.Media.WIDTH,
                    MediaStore.Video.Media.HEIGHT,
                    MediaStore.Video.Media.DATE_MODIFIED,
                    MediaStore.Video.Media.RELATIVE_PATH,
                )
                activity.contentResolver.query(
                    collection,
                    projection,
                    null,
                    null,
                    "${MediaStore.Video.Media.DATE_MODIFIED} DESC",
                )?.use { cursor ->
                    val idIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
                    val nameIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
                    val durationIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
                    val sizeIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.SIZE)
                    val widthIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.WIDTH)
                    val heightIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.HEIGHT)
                    val modifiedIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATE_MODIFIED)
                    val folderIndex = cursor.getColumnIndex(MediaStore.Video.Media.RELATIVE_PATH)
                    while (cursor.moveToNext()) {
                        val id = cursor.getLong(idIndex)
                        val uri = ContentUris.withAppendedId(collection, id).toString()
                        videos.add(
                            mapOf(
                                "id" to id.toString(),
                                "uri" to uri,
                                "name" to (cursor.getString(nameIndex) ?: "未命名视频"),
                                "durationMs" to cursor.getLong(durationIndex),
                                "sizeBytes" to cursor.getLong(sizeIndex),
                                "width" to cursor.getInt(widthIndex),
                                "height" to cursor.getInt(heightIndex),
                                "modifiedAt" to cursor.getLong(modifiedIndex),
                                "folder" to if (folderIndex >= 0) (cursor.getString(folderIndex) ?: "") else "",
                            ),
                        )
                    }
                }
            } catch (_: Exception) {
                // 权限被回收或媒体库查询失败时返回空列表，由页面显示空态 / 权限态
            }
            activity.runOnUiThread { result.success(videos) }
        }
    }

    private fun loadThumbnail(call: MethodCall, result: MethodChannel.Result) {
        val rawUri = call.argument<String>("uri")
        val width = (call.argument<Int>("width") ?: 320).coerceIn(64, 1280)
        val height = (call.argument<Int>("height") ?: 320).coerceIn(64, 1280)
        if (rawUri.isNullOrBlank()) {
            result.success(null)
            return
        }
        executor.execute {
            val bytes = try {
                val bitmap = activity.contentResolver.loadThumbnail(
                    Uri.parse(rawUri),
                    Size(width, height),
                    null,
                )
                val output = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.JPEG, 82, output)
                bitmap.recycle()
                output.toByteArray()
            } catch (_: Exception) {
                null
            }
            activity.runOnUiThread { result.success(bytes) }
        }
    }

    companion object {
        const val CHANNEL = "chengyu/video_library"
        const val METHOD_STATUS = "status"
        const val METHOD_REQUEST_PERMISSION = "requestPermission"
        const val METHOD_OPEN_SETTINGS = "openSettings"
        const val METHOD_LIST_VIDEOS = "listVideos"
        const val METHOD_LOAD_THUMBNAIL = "loadThumbnail"
        private const val REQUEST_VIDEO_PERMISSION = 501
    }
}
