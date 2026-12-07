import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../shared/providers/infrastructure_providers.dart';

/// Persisted setting: when true, saving in Edit Song Details automatically writes
/// tags & album art directly into the audio file without prompting each time.
final directMetadataWriteProvider = StateProvider<bool>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return prefs.getBool('direct_metadata_write') ?? false;
});

class TagWriteRequest {
  const TagWriteRequest({
    required this.songId,
    required this.filePath,
    this.title,
    this.artist,
    this.album,
    this.genre,
    this.year,
    this.trackNumber,
    this.artworkPath,
    this.clearArtwork = false,
    this.lyrics,
  });

  final int songId;
  final String filePath;
  final String? title;
  final String? artist;
  final String? album;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final String? artworkPath;
  final bool clearArtwork;
  final String? lyrics;

  Map<String, dynamic> toMap() => {
        'songId': songId,
        'filePath': filePath,
        'title': title,
        'artist': artist,
        'album': album,
        'genre': genre,
        'year': year,
        'trackNumber': trackNumber,
        'artworkPath': artworkPath,
        'clearArtwork': clearArtwork,
        'lyrics': lyrics,
      };
}

class TagWriteResult {
  const TagWriteResult({
    required this.success,
    required this.updatedCount,
    required this.failedCount,
    this.denied = false,
  });

  final bool success;
  final int updatedCount;
  final int failedCount;
  final bool denied;
}

class AudioTagWriterService {
  AudioTagWriterService._();
  static final AudioTagWriterService instance = AudioTagWriterService._();

  static const _channel = MethodChannel('com.apex.musicplayer/tag_writer');

  Future<TagWriteResult> writeTags(List<TagWriteRequest> items) async {
    if (items.isEmpty) {
      return const TagWriteResult(success: true, updatedCount: 0, failedCount: 0);
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'writeAudioTags',
        {'items': items.map((e) => e.toMap()).toList()},
      );
      return TagWriteResult(
        success: (raw?['success'] as bool?) ?? false,
        updatedCount: (raw?['updatedCount'] as int?) ?? 0,
        failedCount: (raw?['failedCount'] as int?) ?? 0,
        denied: (raw?['denied'] as bool?) ?? false,
      );
    } catch (e) {
      debugPrint('[AudioTagWriterService] writeTags failed: $e');
      return TagWriteResult(
        success: false,
        updatedCount: 0,
        failedCount: items.length,
      );
    }
  }
}

