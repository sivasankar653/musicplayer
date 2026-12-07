package com.apex.musicplayer

import android.app.Activity
import android.content.ContentUris
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import org.jaudiotagger.audio.AudioFileIO
import org.jaudiotagger.tag.FieldKey
import org.jaudiotagger.tag.images.ArtworkFactory
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer

data class TagWriteItem(
    val songId: Long,
    val filePath: String,
    val title: String? = null,
    val artist: String? = null,
    val album: String? = null,
    val genre: String? = null,
    val year: Int? = null,
    val trackNumber: Int? = null,
    val artworkPath: String? = null,
    val clearArtwork: Boolean = false,
    val lyrics: String? = null,
)

object AudioTagWriter {
    fun needsMediaStorePermission(items: List<TagWriteItem>): List<Uri> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        val uris = mutableListOf<Uri>()
        for (item in items) {
            val f = File(item.filePath)
            if ((!f.exists() || !f.canWrite()) && item.songId > 0) {
                uris.add(
                    ContentUris.withAppendedId(
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                        item.songId
                    )
                )
            }
        }
        return uris
    }

    fun writeAll(activity: Activity, items: List<TagWriteItem>): Pair<Int, Int> {
        var updated = 0
        var failed = 0
        val scannedPaths = mutableListOf<String>()

        for (item in items) {
            try {
                if (writeSingle(activity, item)) {
                    updated++
                    if (item.filePath.isNotEmpty()) {
                        scannedPaths.add(item.filePath)
                    }
                } else {
                    failed++
                }
            } catch (e: Exception) {
                e.printStackTrace()
                failed++
            }
        }

        if (scannedPaths.isNotEmpty()) {
            MediaScannerConnection.scanFile(
                activity.applicationContext,
                scannedPaths.toTypedArray(),
                null,
                null
            )
        }
        return Pair(updated, failed)
    }

    private fun writeSingle(activity: Activity, item: TagWriteItem): Boolean {
        val origFile = File(item.filePath)
        val ext = origFile.extension.ifEmpty { "mp3" }
        val tempFile = File.createTempFile("apex_tag_", ".$ext", activity.cacheDir)

        try {
            val uri = if (item.songId > 0) {
                ContentUris.withAppendedId(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    item.songId
                )
            } else null

            // 1. Copy source audio into tempFile
            if (origFile.exists() && origFile.canRead()) {
                origFile.inputStream().use { input ->
                    FileOutputStream(tempFile).use { output -> input.copyTo(output) }
                }
            } else if (uri != null) {
                val input = activity.contentResolver.openInputStream(uri) ?: return false
                input.use { ins ->
                    FileOutputStream(tempFile).use { outs -> ins.copyTo(outs) }
                }
            } else {
                return false
            }

            val isMp4Family = ext.lowercase() in setOf("m4a", "mp4", "aac", "m4b", "3gp")

            // 2. Modify ID3 / audio tags with Jaudiotagger
            val audioFile = AudioFileIO.read(tempFile)
            val tag = audioFile.tagOrCreateAndSetDefault

            item.title?.let { if (it.isNotEmpty()) tag.setField(FieldKey.TITLE, it) }
            item.artist?.let { if (it.isNotEmpty()) tag.setField(FieldKey.ARTIST, it) }
            item.album?.let { if (it.isNotEmpty()) tag.setField(FieldKey.ALBUM, it) }
            item.genre?.let { if (it.isNotEmpty()) tag.setField(FieldKey.GENRE, it) }
            item.year?.let { if (it > 0) tag.setField(FieldKey.YEAR, it.toString()) }
            item.trackNumber?.let { if (it > 0) tag.setField(FieldKey.TRACK, it.toString()) }
            item.lyrics?.let { if (it.isNotEmpty()) tag.setField(FieldKey.LYRICS, it) }

            if (item.clearArtwork) {
                tag.deleteArtworkField()
            } else if (!item.artworkPath.isNullOrEmpty()) {
                val artFile = File(item.artworkPath)
                if (artFile.exists()) {
                    tag.deleteArtworkField()
                    val artwork = ArtworkFactory.createArtworkFromFile(artFile)
                    tag.setField(artwork)
                }
            }

            audioFile.commit()

            // 3. Fix Jaudiotagger's co64 (64-bit chunk offset) bug on MP4/M4A files
            if (isMp4Family) {
                fixMp4Co64OffsetsIfNeeded(tempFile)
            }

            // 4. Verify the modified tempFile is genuinely playable before overwriting original!
            if (!verifyPlayableWithMediaExtractor(tempFile)) {
                return false
            }

            // 5. Write verified tempFile back to storage
            if (origFile.exists() && origFile.canWrite()) {
                tempFile.inputStream().use { input ->
                    FileOutputStream(origFile, false).use { output -> input.copyTo(output) }
                }
            } else if (uri != null) {
                val output = activity.contentResolver.openOutputStream(uri, "wt") ?: return false
                output.use { outs ->
                    tempFile.inputStream().use { ins -> ins.copyTo(outs) }
                }
            } else {
                return false
            }

            return true
        } finally {
            if (tempFile.exists()) tempFile.delete()
        }
    }

    private fun verifyPlayableWithMediaExtractor(file: File): Boolean {
        val extractor = MediaExtractor()
        return try {
            extractor.setDataSource(file.absolutePath)
            var audioTrackIndex = -1
            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    break
                }
            }
            if (audioTrackIndex < 0) return false
            extractor.selectTrack(audioTrackIndex)
            val buf = ByteBuffer.allocate(16384)
            val sampleSize = extractor.readSampleData(buf, 0)
            sampleSize > 0
        } catch (e: Exception) {
            e.printStackTrace()
            false
        } finally {
            try {
                extractor.release()
            } catch (_: Exception) {}
        }
    }

    private fun findMp4BoxBounds(file: File, targetType: String): Pair<Long, Long>? {
        RandomAccessFile(file, "r").use { raf ->
            val len = raf.length()
            var pos = 0L
            val header = ByteArray(8)
            while (pos + 8L <= len) {
                raf.seek(pos)
                raf.readFully(header)
                val size32 = readUInt32(header, 0)
                val type = String(header, 4, 4, Charsets.US_ASCII)
                val boxSize = when (size32) {
                    0L -> len - pos
                    1L -> {
                        if (pos + 16L > len) return null
                        val ext = ByteArray(8)
                        raf.readFully(ext)
                        readInt64(ext, 0)
                    }
                    else -> size32
                }
                if (boxSize < 8L) return null
                if (type == targetType) return Pair(pos, pos + boxSize)
                pos += boxSize
            }
        }
        return null
    }

    private fun fixMp4Co64OffsetsIfNeeded(file: File) {
        val mdatBounds = findMp4BoxBounds(file, "mdat") ?: return
        val moovBounds = findMp4BoxBounds(file, "moov") ?: return
        val newMdatOffset = mdatBounds.first
        val newMdatEnd = mdatBounds.second

        RandomAccessFile(file, "rw").use { raf ->
            val totalAudioBytes = sumStszBytesInContainer(raf, moovBounds.first + 8L, moovBounds.second)
            val expectedFirstChunk = if (totalAudioBytes > 0L && newMdatEnd - totalAudioBytes >= newMdatOffset + 8L) {
                newMdatEnd - totalAudioBytes
            } else {
                newMdatOffset + 8L
            }
            shiftCo64InContainer(raf, moovBounds.first + 8L, moovBounds.second, expectedFirstChunk, newMdatOffset)
        }
    }

    private fun sumStszBytesInContainer(raf: RandomAccessFile, start: Long, end: Long): Long {
        val containerTypes = setOf("trak", "mdia", "minf", "stbl")
        var pos = start
        val header = ByteArray(8)
        while (pos + 8L <= end) {
            raf.seek(pos)
            raf.readFully(header)
            val boxSize = readUInt32(header, 0)
            val type = String(header, 4, 4, Charsets.US_ASCII)
            if (boxSize < 8L || pos + boxSize > end) break
            if (type in containerTypes) {
                val res = sumStszBytesInContainer(raf, pos + 8L, pos + boxSize)
                if (res > 0L) return res
            } else if (type == "stsz" && boxSize >= 20L) {
                raf.seek(pos + 12L)
                val meta = ByteArray(8)
                raf.readFully(meta)
                val sampleSize = readUInt32(meta, 0)
                val sampleCount = readUInt32(meta, 4)
                if (sampleSize > 0L) {
                    return sampleSize * sampleCount
                } else if (sampleCount > 0L && pos + 20L + sampleCount * 4L <= pos + boxSize) {
                    val buf = ByteArray((sampleCount * 4L).toInt())
                    raf.readFully(buf)
                    var sum = 0L
                    for (i in 0 until sampleCount.toInt()) {
                        sum += readUInt32(buf, i * 4)
                    }
                    return sum
                }
            }
            pos += boxSize
        }
        return -1L
    }

    private fun shiftCo64InContainer(
        raf: RandomAccessFile,
        start: Long,
        end: Long,
        expectedFirstChunk: Long,
        newMdatOffset: Long,
    ) {
        val containerTypes = setOf("trak", "mdia", "minf", "stbl")
        var pos = start
        val header = ByteArray(8)
        while (pos + 8L <= end) {
            raf.seek(pos)
            raf.readFully(header)
            val boxSize = readUInt32(header, 0)
            val type = String(header, 4, 4, Charsets.US_ASCII)
            if (boxSize < 8L || pos + boxSize > end) break

            if (type in containerTypes) {
                shiftCo64InContainer(raf, pos + 8L, pos + boxSize, expectedFirstChunk, newMdatOffset)
            } else if (type == "co64" && boxSize >= 16L) {
                raf.seek(pos + 12L)
                val countBytes = ByteArray(4)
                raf.readFully(countBytes)
                val count = readUInt32(countBytes, 0).toInt()
                if (count > 0 && pos + 16L + count * 8L <= pos + boxSize) {
                    val entryBytes = ByteArray(8)
                    raf.seek(pos + 16L)
                    raf.readFully(entryBytes)
                    val firstOffset = readInt64(entryBytes, 0)
                    // Only shift if Jaudiotagger left firstOffset pointing before the new mdat payload
                    if (firstOffset < newMdatOffset + 8L) {
                        val delta = expectedFirstChunk - firstOffset
                        if (delta != 0L) {
                            for (i in 0 until count) {
                                val entryPos = pos + 16L + i * 8L
                                raf.seek(entryPos)
                                raf.readFully(entryBytes)
                                val oldVal = readInt64(entryBytes, 0)
                                val newVal = oldVal + delta
                                writeInt64(entryBytes, newVal)
                                raf.seek(entryPos)
                                raf.write(entryBytes)
                            }
                        }
                    }
                }
            }
            pos += boxSize
        }
    }

    private fun readUInt32(b: ByteArray, off: Int): Long {
        return ((b[off].toLong() and 0xFF) shl 24) or
            ((b[off + 1].toLong() and 0xFF) shl 16) or
            ((b[off + 2].toLong() and 0xFF) shl 8) or
            (b[off + 3].toLong() and 0xFF)
    }

    private fun readInt64(b: ByteArray, off: Int): Long {
        var v = 0L
        for (i in 0 until 8) {
            v = (v shl 8) or (b[off + i].toLong() and 0xFF)
        }
        return v
    }

    private fun writeInt64(b: ByteArray, value: Long) {
        for (i in 0 until 8) {
            b[7 - i] = ((value ushr (i * 8)) and 0xFF).toByte()
        }
    }
}
