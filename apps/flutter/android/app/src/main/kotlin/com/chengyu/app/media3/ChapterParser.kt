package com.chengyu.app.media3

import android.content.Context
import android.net.Uri
import java.io.BufferedInputStream
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileInputStream
import java.io.InputStream

/** 视频内嵌章节：标题 + 起止毫秒。 */
data class ChapterInfo(
    val title: String,
    val startMs: Long,
    val endMs: Long,
)

/**
 * 本地视频章节解析：MP4 / MOV 的 Nero `chpl` 章节盒与 MKV / WebM 的 EBML
 * `Chapters` 元素。只读取容器头与章节元数据，跳过 `mdat` / `Cluster` 大块数据。
 */
object ChapterParser {
    private const val MAX_CHAPTERS = 500
    private const val MAX_META_BYTES = 4 * 1024 * 1024

    fun parse(context: Context, uri: Uri): List<ChapterInfo> {
        return try {
            val stream: InputStream? = when (uri.scheme) {
                "content" -> context.contentResolver.openInputStream(uri)
                "file", null -> FileInputStream(File(uri.path ?: uri.toString()))
                else -> null
            }
            stream?.use { parseStream(it) } ?: emptyList()
        } catch (_: Throwable) {
            emptyList()
        }
    }

    fun parseFile(file: File): List<ChapterInfo> {
        return try {
            FileInputStream(file).use { parseStream(it) }
        } catch (_: Throwable) {
            emptyList()
        }
    }

    fun parseBytes(bytes: ByteArray): List<ChapterInfo> {
        return try {
            parseStream(ByteArrayInputStream(bytes))
        } catch (_: Throwable) {
            emptyList()
        }
    }

    private fun parseStream(raw: InputStream): List<ChapterInfo> {
        val input = CountingInputStream(BufferedInputStream(raw, 64 * 1024))
        val head = ByteArray(4)
        val mark = input.markSupported()
        if (mark) input.mark(16)
        var read = 0
        while (read < 4) {
            val next = input.read(head, read, 4 - read)
            if (next < 0) break
            read += next
        }
        if (mark) input.reset() else return emptyList()
        if (read >= 4 &&
            head[0] == 0x1A.toByte() &&
            head[1] == 0x45.toByte() &&
            head[2] == 0xDF.toByte() &&
            head[3] == 0xA3.toByte()
        ) {
            return parseMkv(input)
        }
        return parseMp4(input)
    }

    // -------------------------------------------------------------------------
    // MP4 / MOV

    private data class BoxHeader(val type: String, val size: Long, val headerSize: Int)

    private fun parseMp4(input: CountingInputStream): List<ChapterInfo> {
        val chapters = mutableListOf<ChapterInfo>()
        var movieDurationMs = 0L

        fun parseBoxes(end: Long) {
            while (end < 0 || input.position < end) {
                val boxStart = input.position
                val header = readBoxHeader(input) ?: break
                val payloadStart = input.position
                if (header.size >= 0 && header.size < header.headerSize.toLong()) break
                val payloadEnd = when {
                    header.size < 0 -> end
                    else -> payloadStart + (header.size - header.headerSize)
                }
                if (header.size >= 0 && payloadEnd < payloadStart) break
                when (header.type) {
                    "moov", "udta", "trak", "mdia", "minf", "stbl", "edts", "mvex", "moof", "traf" ->
                        parseBoxes(payloadEnd)
                    "mvhd" -> {
                        val payload = readPayload(input, payloadEnd)
                        if (payload != null) {
                            val duration = parseMvhdDurationMs(payload)
                            if (duration > 0) movieDurationMs = duration
                        }
                    }
                    "chpl" -> {
                        val payload = readPayload(input, payloadEnd)
                        if (payload != null) {
                            val parsed = parseChpl(payload)
                            if (parsed.isNotEmpty()) {
                                chapters.clear()
                                chapters.addAll(parsed)
                            }
                        }
                    }
                    else -> Unit
                }
                if (header.size < 0) break
                if (input.position < payloadEnd) skipTo(input, payloadEnd)
                if (input.position <= boxStart) break
            }
        }

        parseBoxes(-1)
        return normalizeChapters(chapters, movieDurationMs)
    }

    private fun readBoxHeader(input: CountingInputStream): BoxHeader? {
        val size32 = readUInt32OrNull(input) ?: return null
        val typeBytes = readExact(input, 4) ?: return null
        val type = String(typeBytes, Charsets.ISO_8859_1)
        if (type.any { it.code < 32 || it.code > 126 }) return null
        var size = size32
        var headerSize = 8
        if (size32 == 1L) {
            val large = readInt64OrNull(input) ?: return null
            size = large
            headerSize = 16
        } else if (size32 == 0L) {
            size = -1
        }
        return BoxHeader(type, size, headerSize)
    }

    private fun parseMvhdDurationMs(payload: ByteArray): Long {
        if (payload.size < 20) return 0
        val version = payload[0].toInt() and 0xFF
        return if (version == 1) {
            if (payload.size < 32) return 0
            val timescale = readUInt32(payload, 20).toLong()
            val duration = readInt64(payload, 24)
            if (timescale <= 0L || duration <= 0L) 0 else duration * 1000L / timescale
        } else {
            val timescale = readUInt32(payload, 12).toLong()
            val duration = readUInt32(payload, 16).toLong()
            if (timescale <= 0L || duration <= 0L) 0 else duration * 1000L / timescale
        }
    }

    private fun parseChpl(payload: ByteArray): List<ChapterInfo> {
        if (payload.size < 5) return emptyList()
        // Nero chpl：version/flags(4)，v1 可能还有 4 字节保留位，随后 1 字节条数。
        val offsets = intArrayOf(4, 8)
        var emptyParsed = false
        for (offset in offsets) {
            val parsed = tryParseChpl(payload, offset) ?: continue
            if (parsed.isNotEmpty()) return parsed
            emptyParsed = true
        }
        return if (emptyParsed) emptyList() else emptyList()
    }

    private fun tryParseChpl(payload: ByteArray, start: Int): List<ChapterInfo>? {
        if (start >= payload.size) return null
        var pos = start
        val count = payload[pos].toInt() and 0xFF
        pos += 1
        if (count == 0) return emptyList()
        if (count > 255) return null
        val result = mutableListOf<ChapterInfo>()
        var lastStart = -1L
        for (index in 0 until count) {
            if (pos + 9 > payload.size) return null
            val start100 = readInt64(payload, pos)
            pos += 8
            val titleLength = payload[pos].toInt() and 0xFF
            pos += 1
            if (pos + titleLength > payload.size) return null
            val title = String(payload, pos, titleLength, Charsets.UTF_8).trim()
            pos += titleLength
            val startMs = start100 / 10000L
            if (startMs < 0 || (lastStart >= 0 && startMs < lastStart)) return null
            lastStart = startMs
            result.add(
                ChapterInfo(
                    title = title.ifEmpty { "章节 ${index + 1}" },
                    startMs = startMs,
                    endMs = startMs,
                ),
            )
            if (result.size >= MAX_CHAPTERS) break
        }
        return result
    }

    // -------------------------------------------------------------------------
    // MKV / WebM

    private fun parseMkv(input: CountingInputStream): List<ChapterInfo> {
        var timestampScale = 1_000_000L
        var durationUnits = 0.0
        val chapters = mutableListOf<ChapterInfo>()

        fun parseInfo(end: Long) {
            while (end < 0 || input.position < end) {
                val id = readElementId(input) ?: break
                val size = readElementSize(input) ?: break
                if (size < 0) break
                val payloadStart = input.position
                val payloadEnd = payloadStart + size
                when (id) {
                    ELEMENT_TIMESTAMP_SCALE -> {
                        val values = readElementBytes(input, size)
                        if (values != null && values.isNotEmpty()) {
                            val scale = readUnsignedBigEndian(values)
                            if (scale > 0) timestampScale = scale
                        }
                    }
                    ELEMENT_DURATION -> {
                        val values = readElementBytes(input, size)
                        if (values != null) {
                            durationUnits = when (values.size) {
                                4 -> readFloat32(values).toDouble()
                                8 -> readFloat64(values)
                                else -> durationUnits
                            }
                        }
                    }
                    else -> Unit
                }
                if (input.position < payloadEnd) skipTo(input, payloadEnd)
            }
        }

        fun parseDisplay(end: Long): String? {
            var title: String? = null
            while (end < 0 || input.position < end) {
                val id = readElementId(input) ?: break
                val size = readElementSize(input) ?: break
                if (size < 0) break
                val payloadStart = input.position
                val payloadEnd = payloadStart + size
                if (id == ELEMENT_CHAP_STRING && size <= 1024) {
                    val bytes = readElementBytes(input, size)
                    if (bytes != null) {
                        title = String(bytes, Charsets.UTF_8).trim()
                    }
                }
                if (input.position < payloadEnd) skipTo(input, payloadEnd)
            }
            return title
        }

        fun parseAtom(end: Long) {
            var startNs = -1L
            var endNs = -1L
            var title: String? = null
            while (end < 0 || input.position < end) {
                val id = readElementId(input) ?: break
                val size = readElementSize(input) ?: break
                if (size < 0) break
                val payloadStart = input.position
                val payloadEnd = payloadStart + size
                when (id) {
                    ELEMENT_CHAP_TIME_START -> {
                        val bytes = readElementBytes(input, size)
                        if (bytes != null && bytes.isNotEmpty()) startNs = readUnsignedBigEndian(bytes)
                    }
                    ELEMENT_CHAP_TIME_END -> {
                        val bytes = readElementBytes(input, size)
                        if (bytes != null && bytes.isNotEmpty()) endNs = readUnsignedBigEndian(bytes)
                    }
                    ELEMENT_CHAP_DISPLAY -> {
                        val parsed = parseDisplay(payloadEnd)
                        if (title == null && !parsed.isNullOrBlank()) title = parsed
                    }
                    ELEMENT_CHAPTER_ATOM -> Unit
                }
                if (input.position < payloadEnd) skipTo(input, payloadEnd)
            }
            if (startNs < 0) return
            val startMs = startNs / 1_000_000L
            val endMs = if (endNs > startNs) endNs / 1_000_000L else startMs
            chapters.add(
                ChapterInfo(
                    title = title?.takeIf { it.isNotEmpty() } ?: "章节 ${chapters.size + 1}",
                    startMs = startMs.coerceAtLeast(0L),
                    endMs = endMs,
                ),
            )
        }

        fun parseEdition(end: Long) {
            while (end < 0 || input.position < end) {
                val id = readElementId(input) ?: break
                val size = readElementSize(input) ?: break
                if (size < 0) break
                val payloadStart = input.position
                val payloadEnd = payloadStart + size
                if (id == ELEMENT_CHAPTER_ATOM && chapters.size < MAX_CHAPTERS) {
                    parseAtom(payloadEnd)
                }
                if (input.position < payloadEnd) skipTo(input, payloadEnd)
            }
        }

        fun parseChapters(end: Long) {
            while (end < 0 || input.position < end) {
                val id = readElementId(input) ?: break
                val size = readElementSize(input) ?: break
                if (size < 0) break
                val payloadStart = input.position
                val payloadEnd = payloadStart + size
                if (id == ELEMENT_EDITION_ENTRY) parseEdition(payloadEnd)
                if (input.position < payloadEnd) skipTo(input, payloadEnd)
            }
        }

        fun parseSegment(end: Long) {
            while (end < 0 || input.position < end) {
                val id = readElementId(input) ?: break
                val size = readElementSize(input) ?: break
                val payloadStart = input.position
                if (size < 0 && id != ELEMENT_SEGMENT) break
                val payloadEnd = if (size < 0) end else payloadStart + size
                when (id) {
                    ELEMENT_INFO -> parseInfo(payloadEnd)
                    ELEMENT_CHAPTERS -> parseChapters(payloadEnd)
                    ELEMENT_SEGMENT -> parseSegment(payloadEnd)
                    else -> Unit
                }
                if (size < 0) break
                if (input.position < payloadEnd) skipTo(input, payloadEnd)
                if (input.position <= payloadStart && payloadEnd > payloadStart) break
            }
        }

        // 顶层：EBML 头 + Segment。
        while (true) {
            val id = readElementId(input) ?: break
            val size = readElementSize(input) ?: break
            val payloadStart = input.position
            if (size < 0 && id != ELEMENT_SEGMENT) break
            val payloadEnd = if (size < 0) -1L else payloadStart + size
            if (id == ELEMENT_SEGMENT) parseSegment(payloadEnd)
            if (size < 0) break
            if (input.position < payloadEnd) skipTo(input, payloadEnd)
        }

        val durationMs = if (durationUnits > 0 && timestampScale > 0) {
            (durationUnits * timestampScale / 1_000_000.0).toLong()
        } else {
            0L
        }
        return normalizeChapters(chapters, durationMs)
    }

    private const val ELEMENT_SEGMENT = 0x18538067L
    private const val ELEMENT_INFO = 0x1549A966L
    private const val ELEMENT_TIMESTAMP_SCALE = 0x2AD7B1L
    private const val ELEMENT_DURATION = 0x4489L
    private const val ELEMENT_CHAPTERS = 0x1043A770L
    private const val ELEMENT_EDITION_ENTRY = 0x45B9L
    private const val ELEMENT_CHAPTER_ATOM = 0xB6L
    private const val ELEMENT_CHAP_TIME_START = 0x91L
    private const val ELEMENT_CHAP_TIME_END = 0x92L
    private const val ELEMENT_CHAP_DISPLAY = 0x80L
    private const val ELEMENT_CHAP_STRING = 0x85L

    private fun readElementId(input: CountingInputStream): Long? {
        val first = input.read()
        if (first < 0 || first == 0) return null
        var mask = 0x80
        var length = 1
        while ((first and mask) == 0) {
            mask = mask shr 1
            length += 1
            if (length > 4) return null
        }
        var value = first.toLong()
        for (index in 1 until length) {
            val next = input.read()
            if (next < 0) return null
            value = (value shl 8) or next.toLong()
        }
        return value
    }

    private fun readElementSize(input: CountingInputStream): Long? {
        val first = input.read()
        if (first < 0 || first == 0) return null
        var mask = 0x80
        var length = 1
        while ((first and mask) == 0) {
            mask = mask shr 1
            length += 1
            if (length > 8) return null
        }
        val payloadMask = mask - 1
        var value = (first and payloadMask).toLong()
        var allOnes = (first and payloadMask) == payloadMask
        for (index in 1 until length) {
            val next = input.read()
            if (next < 0) return null
            value = (value shl 8) or next.toLong()
            if (next != 0xFF) allOnes = false
        }
        return if (allOnes) -1L else value
    }

    private fun readElementBytes(input: CountingInputStream, size: Long): ByteArray? {
        if (size < 0 || size > 1024 * 1024) return null
        val bytes = ByteArray(size.toInt())
        var offset = 0
        while (offset < bytes.size) {
            val read = input.read(bytes, offset, bytes.size - offset)
            if (read < 0) return null
            offset += read
        }
        return bytes
    }

    // -------------------------------------------------------------------------
    // Helpers

    private fun normalizeChapters(raw: List<ChapterInfo>, durationMs: Long): List<ChapterInfo> {
        if (raw.isEmpty()) return emptyList()
        val sorted = raw.sortedBy { it.startMs }.take(MAX_CHAPTERS).toMutableList()
        val result = mutableListOf<ChapterInfo>()
        for (index in sorted.indices) {
            val current = sorted[index]
            var end = current.endMs
            if (end <= current.startMs) {
                val nextStart = sorted.getOrNull(index + 1)?.startMs
                end = when {
                    nextStart != null && nextStart > current.startMs -> nextStart
                    durationMs > current.startMs -> durationMs
                    else -> current.startMs + 1000L
                }
            }
            result.add(
                ChapterInfo(
                    title = current.title.ifBlank { "章节 ${index + 1}" },
                    startMs = current.startMs.coerceAtLeast(0L),
                    endMs = end,
                ),
            )
        }
        return result
    }

    private fun readUInt32(input: CountingInputStream): Long? {
        val bytes = readExact(input, 4) ?: return null
        return readUInt32(bytes, 0).toLong()
    }

    private fun readUInt32OrNull(input: CountingInputStream): Long? = readUInt32(input)

    private fun readInt64OrNull(input: CountingInputStream): Long? {
        val bytes = readExact(input, 8) ?: return null
        return readInt64(bytes, 0)
    }

    private fun readExact(input: CountingInputStream, count: Int): ByteArray? {
        val bytes = ByteArray(count)
        var offset = 0
        while (offset < count) {
            val read = input.read(bytes, offset, count - offset)
            if (read < 0) return null
            offset += read
        }
        return bytes
    }

    private fun readPayload(input: CountingInputStream, end: Long): ByteArray? {
        if (end < 0) return null
        val remaining = input.position
        val size = end - remaining
        if (size < 0 || size > MAX_META_BYTES) {
            skipTo(input, end)
            return null
        }
        return readExact(input, size.toInt())
    }

    private fun skipTo(input: CountingInputStream, end: Long) {
        if (end < 0) return
        var remaining = end - input.position
        while (remaining > 0) {
            val skipped = input.skip(remaining)
            if (skipped <= 0) {
                if (input.read() < 0) return
                remaining -= 1
            } else {
                remaining -= skipped
            }
        }
    }

    private fun readUInt32(bytes: ByteArray, offset: Int): Int {
        return ((bytes[offset].toInt() and 0xFF) shl 24) or
            ((bytes[offset + 1].toInt() and 0xFF) shl 16) or
            ((bytes[offset + 2].toInt() and 0xFF) shl 8) or
            (bytes[offset + 3].toInt() and 0xFF)
    }

    private fun readInt64(bytes: ByteArray, offset: Int): Long {
        var value = 0L
        for (i in 0 until 8) {
            value = (value shl 8) or (bytes[offset + i].toLong() and 0xFF)
        }
        return value
    }

    private fun readUnsignedBigEndian(bytes: ByteArray): Long {
        var value = 0L
        for (byte in bytes) {
            value = (value shl 8) or (byte.toLong() and 0xFF)
        }
        return value
    }

    private fun readFloat32(bytes: ByteArray): Float {
        val bits = readUInt32(bytes, 0)
        return Float.fromBits(bits)
    }

    private fun readFloat64(bytes: ByteArray): Double {
        val bits = readInt64(bytes, 0)
        return Double.fromBits(bits)
    }

    /** 记录逻辑读取位置，供 EBML / box 边界解析使用。 */
    private class CountingInputStream(private val source: InputStream) : InputStream() {
        var position: Long = 0
            private set

        override fun read(): Int {
            val value = source.read()
            if (value >= 0) position += 1
            return value
        }

        override fun read(b: ByteArray, off: Int, len: Int): Int {
            val count = source.read(b, off, len)
            if (count > 0) position += count
            return count
        }

        override fun skip(n: Long): Long {
            val skipped = source.skip(n)
            if (skipped > 0) position += skipped
            return skipped
        }

        override fun available(): Int = source.available()

        private var markedPosition: Long = 0

        override fun markSupported(): Boolean = source.markSupported()

        override fun mark(readlimit: Int) {
            source.mark(readlimit)
            markedPosition = position
        }

        override fun reset() {
            source.reset()
            position = markedPosition
        }
    }
}
