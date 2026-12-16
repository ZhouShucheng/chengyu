package com.mytoolbox.toolbox_app.storage

import java.io.File
import java.util.Locale

const val TASK_WORK_PREFIX = ".tbx-"

/**
 * 原生文件路径策略。只依赖 JDK，不依赖 Android 框架，便于 JVM 单测。
 *
 * 约定：带 Canonical 语义的入参由调用方先用 [File.canonicalPath] 规范化。
 */
object PathPolicy {
    fun normalizeRelativeFolder(raw: String?): String {
        if (raw.isNullOrBlank()) return ""
        val parts = raw.replace('\\', '/')
            .split('/')
            .map { it.trim() }
            .filter { it.isNotEmpty() && it != "." }
        if (parts.any { it == ".." }) throw IllegalArgumentException("非法下载目录")
        return parts.joinToString("/")
    }

    /** 下载目录里的同名文件夹名：拒绝空值、`.` / `..`、路径分隔符与控制字符。 */
    fun normalizeDownloadFolderName(raw: String?): String? {
        val name = raw?.trim() ?: return null
        if (name.isEmpty() || name == "." || name == "..") return null
        if (name.any { it == '/' || it == '\\' || it.code < 0x20 || it.code == 0x7f }) return null
        return name
    }

    private fun isWithin(canonical: String, root: String): Boolean =
        canonical == root || canonical.startsWith("$root${File.separator}")

    /** 公共 Download 下隐藏的任务工作目录：`<Download>/<folder>/.tbx-<taskId>/...`。 */
    fun isPublicTaskWork(canonical: String, canonicalPublicDownloads: String): Boolean {
        if (!canonical.startsWith("$canonicalPublicDownloads${File.separator}")) return false
        val relative = canonical.substring(canonicalPublicDownloads.length + 1)
        return relative.split(File.separatorChar).any { it.startsWith(TASK_WORK_PREFIX) }
    }

    fun isAllowedPath(
        canonical: String,
        canonicalPrivateRoots: List<String>,
        canonicalPublicDownloads: String,
    ): Boolean {
        if (canonicalPrivateRoots.any { isWithin(canonical, it) }) return true
        return isPublicTaskWork(canonical, canonicalPublicDownloads)
    }

    /**
     * 把 SAF 树 URI 的 authority + tree documentId 解析成 Download 内的相对目录。
     * 只接受 primary 卷且位于公共 Download 之内的目录；Download 本身返回空串。
     */
    fun resolveDownloadFolder(
        authority: String?,
        treeDocumentId: String?,
        primaryRoot: String,
        publicDownloadsDir: String,
    ): String? {
        if (authority != "com.android.externalstorage.documents") return null
        if (treeDocumentId == null) return null
        val sep = treeDocumentId.indexOf(':')
        if (sep < 0) return null
        if (treeDocumentId.substring(0, sep) != "primary") return null
        val relative = treeDocumentId.substring(sep + 1).trim('/')
        val download = File(publicDownloadsDir).canonicalFile
        val base = File(primaryRoot).canonicalFile
        val target = if (relative.isEmpty()) base else File(base, relative).canonicalFile
        if (target != download && !target.path.startsWith(download.path + File.separator)) {
            return null
        }
        if (target == download) return ""
        return target.path.substring(download.path.length + 1).replace(File.separatorChar, '/')
    }

    fun mimeForFileName(fileName: String): String {
        val lower = fileName.lowercase(Locale.ROOT)
        return when {
            lower.endsWith(".mp4") || lower.endsWith(".m4v") -> "video/mp4"
            lower.endsWith(".m4a") -> "audio/mp4"
            lower.endsWith(".aac") -> "audio/aac"
            lower.endsWith(".mp3") -> "audio/mpeg"
            lower.endsWith(".jpg") || lower.endsWith(".jpeg") -> "image/jpeg"
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".webp") -> "image/webp"
            lower.endsWith(".gif") -> "image/gif"
            lower.endsWith(".zip") -> "application/zip"
            lower.endsWith(".tooltheme") -> "application/zip"
            else -> "application/octet-stream"
        }
    }
}
