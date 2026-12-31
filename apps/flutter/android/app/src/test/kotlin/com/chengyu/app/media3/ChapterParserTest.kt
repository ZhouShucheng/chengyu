package com.chengyu.app.media3

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer

class ChapterParserTest {
    @Test
    fun parsesNeroChplChaptersFromMp4WithMvhdDuration() {
        val chapters = ChapterParser.parseBytes(buildMp4())
        assertEquals(2, chapters.size)
        assertEquals("开场", chapters[0].title)
        assertEquals(0L, chapters[0].startMs)
        assertEquals(5000L, chapters[0].endMs)
        assertEquals("正片", chapters[1].title)
        assertEquals(5000L, chapters[1].startMs)
        assertEquals(120000L, chapters[1].endMs)
    }

    @Test
    fun parsesMkvChaptersWithExplicitStartEndAndTitles() {
        val chapters = ChapterParser.parseBytes(buildMkv())
        assertEquals(2, chapters.size)
        assertEquals("第一章", chapters[0].title)
        assertEquals(0L, chapters[0].startMs)
        assertEquals(2000L, chapters[0].endMs)
        assertEquals("第二章", chapters[1].title)
        assertEquals(2000L, chapters[1].startMs)
        assertEquals(5000L, chapters[1].endMs)
    }

    @Test
    fun malformedOrUnsupportedInputReturnsEmpty() {
        assertTrue(ChapterParser.parseBytes(ByteArray(0)).isEmpty())
        assertTrue(ChapterParser.parseBytes(byteArrayOf(1, 2, 3, 4, 5)).isEmpty())
        val bogusBox = box("ftyp", "isom".toByteArray())
        assertTrue(ChapterParser.parseBytes(bogusBox).isEmpty())
    }

    private fun buildMp4(): ByteArray {
        val mvhdPayload = ByteArrayOutputStream().apply {
            write(ByteArray(4)) // version 0 + flags
            writeU32(0)
            writeU32(0)
            writeU32(1000) // timescale
            writeU32(120_000) // duration ms
        }.toByteArray()
        val chplPayload = ByteArrayOutputStream().apply {
            write(byteArrayOf(1, 0, 0, 0))
            write(2)
            writeChapter(0L, "开场")
            writeChapter(5_000L, "正片")
        }.toByteArray()
        val moov = box(
            "moov",
            box("mvhd", mvhdPayload) +
                box("udta", box("chpl", chplPayload)),
        )
        return box("ftyp", "isom".toByteArray()) + moov
    }

    private fun ByteArrayOutputStream.writeChapter(startMs: Long, title: String) {
        val bytes = ByteBuffer.allocate(8).putLong(startMs * 10_000L).array()
        write(bytes)
        val encoded = title.toByteArray(Charsets.UTF_8)
        write(encoded.size)
        write(encoded)
    }

    private fun buildMkv(): ByteArray {
        val info = element(
            0x1549A966L,
            element(0x2AD7B1L, byteArrayOf(0x0F, 0x42, 0x40)) + // timestamp scale 1ms
                element(
                    0x4489L,
                    ByteBuffer.allocate(8).putDouble(10.0).array(),
                ),
        )
        val chapter1 = element(
            0xB6L,
            element(0x91L, longBytes(0L)) +
                element(0x92L, longBytes(2_000_000_000L)) +
                element(0x80L, element(0x85L, "第一章".toByteArray(Charsets.UTF_8))),
        )
        val chapter2 = element(
            0xB6L,
            element(0x91L, longBytes(2_000_000_000L)) +
                element(0x92L, longBytes(5_000_000_000L)) +
                element(0x80L, element(0x85L, "第二章".toByteArray(Charsets.UTF_8))),
        )
        val chapters = element(
            0x1043A770L,
            element(0x45B9L, chapter1 + chapter2),
        )
        val segmentPayload = info + chapters
        val ebmlHeader = element(0x1A45DFA3L, byteArrayOf())
        val segment = idBytes(0x18538067L) + sizeBytes(segmentPayload.size) + segmentPayload
        return ebmlHeader + segment
    }

    private fun element(id: Long, payload: ByteArray): ByteArray =
        idBytes(id) + sizeBytes(payload.size) + payload

    private fun idBytes(id: Long): ByteArray {
        val bytes = mutableListOf<Byte>()
        var value = id
        while (value > 0) {
            bytes.add(0, (value and 0xFF).toByte())
            value = value shr 8
        }
        return bytes.toByteArray()
    }

    private fun sizeBytes(size: Int): ByteArray {
        if (size < 127) return byteArrayOf((0x80 or size).toByte())
        return byteArrayOf(((size shr 8) and 0x3F or 0x40).toByte(), (size and 0xFF).toByte())
    }

    private fun longBytes(value: Long): ByteArray =
        ByteBuffer.allocate(8).putLong(value).array()

    private fun box(type: String, payload: ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        val size = 8 + payload.size
        out.write((size ushr 24) and 0xFF)
        out.write((size ushr 16) and 0xFF)
        out.write((size ushr 8) and 0xFF)
        out.write(size and 0xFF)
        out.write(type.toByteArray(Charsets.ISO_8859_1))
        out.write(payload)
        return out.toByteArray()
    }

    private fun ByteArrayOutputStream.writeU32(value: Int) {
        write((value ushr 24) and 0xFF)
        write((value ushr 16) and 0xFF)
        write((value ushr 8) and 0xFF)
        write(value and 0xFF)
    }

    private fun ByteArrayOutputStream.writeU32(value: Long) {
        writeU32(value.toInt())
    }
}
