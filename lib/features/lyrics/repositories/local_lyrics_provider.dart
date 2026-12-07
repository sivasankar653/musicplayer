import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import '../../../data/models/song_model.dart';
import '../models/lyrics_model.dart';
import '../parsers/lrc_parser.dart';

/// Provider that extracts lyrics locally from companion files (.lrc, .txt, .qrc, .ttml)
/// or embedded audio file metadata (ID3v2 USLT/SYLT, Vorbis comments, MP4 atoms).
class LocalLyricsProvider {
  const LocalLyricsProvider();

  static const List<String> _supportedExtensions = ['.lrc', '.txt', '.qrc', '.ttml'];

  /// Attempts to find and parse lyrics locally from disk for the given song.
  Future<SongLyrics?> getLocalOrEmbeddedLyrics(ApexSong song) async {
    if (song.path.isEmpty) return null;

    try {
      final songFile = File(song.path);
      if (!await songFile.exists()) return null;

      // 1. Check companion lyric files in the same directory
      final companionLyrics = await _findCompanionLyrics(songFile, song);
      if (companionLyrics != null && companionLyrics.hasLyrics) {
        return companionLyrics;
      }

      // 2. Check embedded lyrics inside the audio file (ID3v2, FLAC, M4A)
      final embeddedLyrics = await _extractEmbeddedLyrics(songFile, song);
      if (embeddedLyrics != null && embeddedLyrics.hasLyrics) {
        return embeddedLyrics;
      }
    } catch (_) {
      // Fallback to online providers
    }

    return null;
  }

  /// Searches the parent directory for companion lyric files.
  Future<SongLyrics?> _findCompanionLyrics(File songFile, ApexSong song) async {
    try {
      final parentDir = songFile.parent;
      if (!await parentDir.exists()) return null;

      final songBaseName = p.basenameWithoutExtension(songFile.path).toLowerCase();
      final songTitle = song.title.toLowerCase();

      // Priority list of candidate file names
      final candidates = <String>{
        songBaseName,
        songTitle,
        '${song.title} - ${song.artist}'.toLowerCase(),
        '${song.artist} - ${song.title}'.toLowerCase(),
      };

      final dirEntities = await parentDir.list().toList();
      for (final entity in dirEntities) {
        if (entity is! File) continue;

        final ext = p.extension(entity.path).toLowerCase();
        if (!_supportedExtensions.contains(ext)) continue;

        final entityBaseName = p.basenameWithoutExtension(entity.path).toLowerCase();
        for (final candidate in candidates) {
          if (entityBaseName == candidate || entityBaseName.contains(songBaseName)) {
            try {
              final bytes = await entity.readAsBytes();
              String content;
              try {
                content = utf8.decode(bytes);
              } catch (_) {
                content = latin1.decode(bytes);
              }
              if (content.startsWith('\uFEFF')) {
                content = content.substring(1);
              }
              if (content.trim().isNotEmpty) {
                return LrcParser.parse(
                  rawContent: content,
                  trackKey: 'local_${song.id}',
                  songId: song.id,
                  title: song.title,
                  artist: song.artist,
                  album: song.album,
                  provider: 'Local/Companion',
                );
              }
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    return null;
  }

  /// Extracts embedded lyrics (ID3v2 USLT/SYLT, Vorbis comments, or M4A lyric atom).
  Future<SongLyrics?> _extractEmbeddedLyrics(File songFile, ApexSong song) async {
    try {
      final length = await songFile.length();
      if (length <= 128) return null;

      final raf = await songFile.open(mode: FileMode.read);
      try {
        final headerBytes = await raf.read(10);
        int readLength = 524288; // 512KB default
        if (headerBytes.length >= 10 &&
            headerBytes[0] == 0x49 &&
            headerBytes[1] == 0x44 &&
            headerBytes[2] == 0x33) {
          final tagSize = ((headerBytes[6] & 0x7F) << 21) |
              ((headerBytes[7] & 0x7F) << 14) |
              ((headerBytes[8] & 0x7F) << 7) |
              (headerBytes[9] & 0x7F);
          readLength = (tagSize + 10).clamp(10, 4194304); // up to 4MB
        }
        await raf.setPosition(0);
        final bytes = await raf.read(readLength.clamp(0, length));
        final rawText = _extractLyricsFromBytes(bytes);
        if (rawText != null && rawText.trim().isNotEmpty) {
          return LrcParser.parse(
            rawContent: rawText.trim(),
            trackKey: 'embedded_${song.id}',
            songId: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            provider: 'Local/Embedded',
          );
        }
      } finally {
        await raf.close();
      }
    } catch (_) {}

    return null;
  }

  /// Scans byte stream for ID3v2 USLT / SYLT, FLAC LYRICS, or M4A ©lyr tags.
  String? _extractLyricsFromBytes(Uint8List bytes) {
    // 1. ID3v2 Tag Check ('ID3')
    if (bytes.length >= 10 && bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
      final majorVersion = bytes[3]; // 3 for ID3v2.3, 4 for ID3v2.4
      // Scan for USLT frame (Unsynchronized lyrics)
      for (int i = 10; i < bytes.length - 16; i++) {
        // Look for 'USLT'
        if (bytes[i] == 0x55 && bytes[i + 1] == 0x53 && bytes[i + 2] == 0x4C && bytes[i + 3] == 0x54) {
          int frameSize;
          if (majorVersion >= 4) {
            frameSize = ((bytes[i + 4] & 0x7F) << 21) |
                ((bytes[i + 5] & 0x7F) << 14) |
                ((bytes[i + 6] & 0x7F) << 7) |
                (bytes[i + 7] & 0x7F);
          } else {
            frameSize = (bytes[i + 4] << 24) |
                (bytes[i + 5] << 16) |
                (bytes[i + 6] << 8) |
                bytes[i + 7];
          }

          if (frameSize > 0) {
            final frameStart = i + 10;
            final end = (frameStart + frameSize).clamp(frameStart, bytes.length);
            final frameData = bytes.sublist(frameStart, end);
            final result = _decodeUsltFrame(frameData);
            if (result != null && result.trim().isNotEmpty) {
              return result;
            }
          }
        }
        // Look for 'SYLT' (Synchronized lyrics)
        if (bytes[i] == 0x53 && bytes[i + 1] == 0x59 && bytes[i + 2] == 0x4C && bytes[i + 3] == 0x54) {
          int frameSize;
          if (majorVersion >= 4) {
            frameSize = ((bytes[i + 4] & 0x7F) << 21) |
                ((bytes[i + 5] & 0x7F) << 14) |
                ((bytes[i + 6] & 0x7F) << 7) |
                (bytes[i + 7] & 0x7F);
          } else {
            frameSize = (bytes[i + 4] << 24) |
                (bytes[i + 5] << 16) |
                (bytes[i + 6] << 8) |
                bytes[i + 7];
          }
          final frameStart = i + 10;
          final end = (frameStart + frameSize).clamp(frameStart, bytes.length);
          final result = _decodeUsltFrame(bytes.sublist(frameStart, end));
          if (result != null && result.trim().isNotEmpty) {
            return result;
          }
        }
      }
    }

    // 2. Vorbis Comment Check in FLAC/OGG ('LYRICS=' or 'UNSYNCEDLYRICS=')
    final latin1String = latin1.decode(bytes, allowInvalid: true);
    final vorbisPatterns = [
      RegExp(r'LYRICS=([^\x00\r\n]+(?:\r?\n[^\x00]+)*)', caseSensitive: false),
      RegExp(r'UNSYNCEDLYRICS=([^\x00\r\n]+(?:\r?\n[^\x00]+)*)', caseSensitive: false),
    ];

    for (final pattern in vorbisPatterns) {
      final match = pattern.firstMatch(latin1String);
      if (match != null && match.group(1) != null) {
        return match.group(1)!.trim();
      }
    }

    // 3. M4A / MP4 ©lyr atom (without 4096 character truncation)
    final lyrIndex = latin1String.indexOf('\u00a9lyr');
    if (lyrIndex != -1 && lyrIndex + 24 < latin1String.length) {
      final chunk = latin1String.substring(
          lyrIndex + 8, (lyrIndex + 65536).clamp(0, latin1String.length));
      final cleanChunk =
          chunk.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '').trim();
      if (cleanChunk.length > 10) {
        return cleanChunk;
      }
    }

    return null;
  }

  /// Decodes an ID3v2 USLT payload (encoding, 3-byte lang, descriptor, text).
  String? _decodeUsltFrame(Uint8List frameData) {
    if (frameData.length <= 4) return null;
    final encoding = frameData[0]; // 0=ISO-8859-1, 1=UTF-16 with BOM, 2=UTF-16BE, 3=UTF-8
    // bytes 1..3: language (e.g. 'eng')
    // remaining: descriptor (null-terminated) + lyrics text
    int offset = 4;
    // Skip descriptor
    if (encoding == 1 || encoding == 2) {
      // 16-bit null terminator (0x00 0x00)
      while (offset < frameData.length - 1) {
        if (frameData[offset] == 0 && frameData[offset + 1] == 0) {
          offset += 2;
          break;
        }
        offset += 2;
      }
    } else {
      // 8-bit null terminator (0x00)
      while (offset < frameData.length) {
        if (frameData[offset] == 0) {
          offset += 1;
          break;
        }
        offset += 1;
      }
    }

    if (offset >= frameData.length) return null;

    final textBytes = frameData.sublist(offset);
    try {
      if (encoding == 3) {
        return utf8.decode(textBytes, allowMalformed: true);
      } else if (encoding == 1 || encoding == 2) {
        return _decodeUtf16(textBytes, isForcedBigEndian: encoding == 2);
      } else {
        return latin1.decode(textBytes, allowInvalid: true);
      }
    } catch (_) {
      return latin1.decode(textBytes, allowInvalid: true);
    }
  }

  String _decodeUtf16(Uint8List bytes, {bool isForcedBigEndian = false}) {
    if (bytes.length < 2) return '';
    bool isBigEndian = isForcedBigEndian;
    int start = 0;
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      isBigEndian = true;
      start = 2;
    } else if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      isBigEndian = false;
      start = 2;
    }

    final buffer = StringBuffer();
    for (int i = start; i < bytes.length - 1; i += 2) {
      final codeUnit = isBigEndian
          ? (bytes[i] << 8) | bytes[i + 1]
          : (bytes[i + 1] << 8) | bytes[i];
      if (codeUnit != 0 && codeUnit != 0xFEFF && codeUnit != 0xFFFE) {
        buffer.writeCharCode(codeUnit);
      }
    }
    return buffer.toString();
  }
}
