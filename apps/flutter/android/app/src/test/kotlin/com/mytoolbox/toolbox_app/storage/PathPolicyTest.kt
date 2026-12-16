package com.mytoolbox.toolbox_app.storage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files

class PathPolicyTest {
    @Test
    fun normalizeRelativeFolderAcceptsNestedPathsAndNormalizesSeparators() {
        assertEquals("", PathPolicy.normalizeRelativeFolder(null))
        assertEquals("", PathPolicy.normalizeRelativeFolder("   "))
        assertEquals("downloads", PathPolicy.normalizeRelativeFolder(" downloads "))
        assertEquals("a/b/c", PathPolicy.normalizeRelativeFolder("a\\b\\c"))
        assertEquals("a/b", PathPolicy.normalizeRelativeFolder("/a//./b/"))
        assertEquals("视频/工具箱", PathPolicy.normalizeRelativeFolder("./视频/工具箱/"))
    }

    @Test
    fun normalizeRelativeFolderRejectsParentTraversal() {
        assertThrows(IllegalArgumentException::class.java) {
            PathPolicy.normalizeRelativeFolder("..")
        }
        assertThrows(IllegalArgumentException::class.java) {
            PathPolicy.normalizeRelativeFolder("a/../b")
        }
        assertThrows(IllegalArgumentException::class.java) {
            PathPolicy.normalizeRelativeFolder("a\\..\\b")
        }
    }

    @Test
    fun normalizeDownloadFolderNameRejectsTraversalAndSeparators() {
        assertEquals("作品", PathPolicy.normalizeDownloadFolderName(" 作品 "))
        assertEquals("作品 (1)", PathPolicy.normalizeDownloadFolderName("作品 (1)"))
        assertNull(PathPolicy.normalizeDownloadFolderName(null))
        assertNull(PathPolicy.normalizeDownloadFolderName("   "))
        assertNull(PathPolicy.normalizeDownloadFolderName("."))
        assertNull(PathPolicy.normalizeDownloadFolderName(".."))
        assertNull(PathPolicy.normalizeDownloadFolderName("a/b"))
        assertNull(PathPolicy.normalizeDownloadFolderName("a\\b"))
        assertNull(PathPolicy.normalizeDownloadFolderName("a\u0000b"))
    }

    @Test
    fun publicTaskWorkRequiresHiddenTaskDirectoryUnderPublicDownloads() {
        val downloads = "/storage/emulated/0/Download"
        assertTrue(PathPolicy.isPublicTaskWork("$downloads/.tbx-1", downloads))
        assertTrue(PathPolicy.isPublicTaskWork("$downloads/视频/.tbx-abc/file.mp4", downloads))
        assertTrue(PathPolicy.isPublicTaskWork("$downloads/a/b/.tbx-x/part", downloads))

        assertFalse(PathPolicy.isPublicTaskWork(downloads, downloads))
        assertFalse(PathPolicy.isPublicTaskWork("$downloads/视频/file.mp4", downloads))
        assertFalse(PathPolicy.isPublicTaskWork("$downloads/.toolbox/file", downloads))
        assertFalse(PathPolicy.isPublicTaskWork("$downloads-other/视频/.tbx-1/file", downloads))
        assertFalse(PathPolicy.isPublicTaskWork("/data/user/0/app/files/.tbx-1", downloads))
    }

    @Test
    fun allowedPathAcceptsPrivateRootsAndPublicTaskWorkOnly() {
        val roots = listOf("/data/user/0/app/files", "/data/user/0/app/cache")
        val downloads = "/storage/emulated/0/Download"
        assertTrue(PathPolicy.isAllowedPath(roots[0], roots, downloads))
        assertTrue(PathPolicy.isAllowedPath("${roots[0]}/tasks/a", roots, downloads))
        assertTrue(PathPolicy.isAllowedPath("${roots[1]}/tmp", roots, downloads))
        assertTrue(PathPolicy.isAllowedPath("$downloads/视频/.tbx-2/a.mp4", roots, downloads))

        assertFalse(PathPolicy.isAllowedPath("${roots[0]}2/a", roots, downloads))
        assertFalse(PathPolicy.isAllowedPath("$downloads/视频/a.mp4", roots, downloads))
        assertFalse(PathPolicy.isAllowedPath("/data/data/other/files/a", roots, downloads))
    }

    @Test
    fun resolveDownloadFolderParsesSafTreeIdsWithoutAndroidUri() {
        val base = Files.createTempDirectory("tbx-path-policy").toFile()
        try {
            val download = File(base, "Download")
            File(download, "Sub/子").mkdirs()
            File(base, "Download2").mkdirs()
            File(base, "outside").mkdirs()
            val primary = base.canonicalPath
            val downloads = download.canonicalPath
            val authority = "com.android.externalstorage.documents"

            assertEquals(
                "",
                PathPolicy.resolveDownloadFolder(authority, "primary:Download", primary, downloads),
            )
            assertEquals(
                "Sub/子",
                PathPolicy.resolveDownloadFolder(
                    authority,
                    "primary:Download/Sub/子",
                    primary,
                    downloads,
                ),
            )
            assertEquals(
                "Sub",
                PathPolicy.resolveDownloadFolder(
                    authority,
                    "primary:Download/Sub/",
                    primary,
                    downloads,
                ),
            )
            assertNull(
                PathPolicy.resolveDownloadFolder(authority, "primary:", primary, downloads),
            )
            assertNull(
                PathPolicy.resolveDownloadFolder(
                    authority,
                    "primary:Download2",
                    primary,
                    downloads,
                ),
            )
            assertNull(
                PathPolicy.resolveDownloadFolder(
                    authority,
                    "primary:Download/../outside",
                    primary,
                    downloads,
                ),
            )
            assertNull(
                PathPolicy.resolveDownloadFolder(
                    authority,
                    "primary:Download/../Download2",
                    primary,
                    downloads,
                ),
            )
            assertNull(
                PathPolicy.resolveDownloadFolder(
                    authority,
                    "1234-5678:Download",
                    primary,
                    downloads,
                ),
            )
            assertNull(
                PathPolicy.resolveDownloadFolder(
                    "com.other.provider",
                    "primary:Download",
                    primary,
                    downloads,
                ),
            )
            assertNull(
                PathPolicy.resolveDownloadFolder(authority, "primary", primary, downloads),
            )
            assertNull(
                PathPolicy.resolveDownloadFolder(authority, null, primary, downloads),
            )
        } finally {
            base.deleteRecursively()
        }
    }

    @Test
    fun mimeForFileNameCoversSupportedMediaAndFallback() {
        assertEquals("video/mp4", PathPolicy.mimeForFileName("a.MP4"))
        assertEquals("video/mp4", PathPolicy.mimeForFileName("a.m4v"))
        assertEquals("audio/mp4", PathPolicy.mimeForFileName("a.m4a"))
        assertEquals("audio/aac", PathPolicy.mimeForFileName("a.aac"))
        assertEquals("audio/mpeg", PathPolicy.mimeForFileName("a.mp3"))
        assertEquals("image/jpeg", PathPolicy.mimeForFileName("a.jpg"))
        assertEquals("image/jpeg", PathPolicy.mimeForFileName("a.JPEG"))
        assertEquals("image/png", PathPolicy.mimeForFileName("a.png"))
        assertEquals("image/webp", PathPolicy.mimeForFileName("a.webp"))
        assertEquals("image/gif", PathPolicy.mimeForFileName("a.gif"))
        assertEquals("application/zip", PathPolicy.mimeForFileName("a.zip"))
        assertEquals("application/zip", PathPolicy.mimeForFileName("a.tooltheme"))
        assertEquals("application/octet-stream", PathPolicy.mimeForFileName("a.bin"))
        assertEquals("application/octet-stream", PathPolicy.mimeForFileName("noext"))
    }

    private fun assertThrows(
        expected: Class<out Throwable>,
        block: () -> Unit,
    ) {
        try {
            block()
        } catch (error: Throwable) {
            if (expected.isInstance(error)) return
            throw AssertionError("抛出了意外异常：$error", error)
        }
        throw AssertionError("应抛出 ${expected.name}")
    }
}
