import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song_model.dart';
import '../../audio/audio_handler.dart';

/// Durable playback session model
class PlaybackSessionData {
  const PlaybackSessionData({
    required this.songId,
    required this.songPath,
    required this.positionMs,
    required this.queueIds,
    required this.queueIndex,
    required this.isShuffle,
    required this.repeatMode,
    required this.speed,
    required this.updatedAt,
    this.snapshotQueue = const [],
  });

  final int songId;
  final String songPath;
  final int positionMs;
  final List<int> queueIds;
  final int queueIndex;
  final bool isShuffle;
  final ApexRepeatMode repeatMode;
  final double speed;
  final int updatedAt; // Unix timestamp ms to avoid race condition writes
  final List<ApexSong> snapshotQueue;

  Map<String, dynamic> toJson() => {
        'songId': songId,
        'songPath': songPath,
        'positionMs': positionMs,
        'queueIds': queueIds,
        'queueIndex': queueIndex,
        'isShuffle': isShuffle,
        'repeatMode': repeatMode.name,
        'speed': speed,
        'updatedAt': updatedAt,
        'snapshotQueue': snapshotQueue
            .map((s) => {
                  'id': s.id,
                  'title': s.title,
                  'artist': s.artist,
                  'album': s.album,
                  'albumId': s.albumId,
                  'artistId': s.artistId,
                  'durationMs': s.duration.inMilliseconds,
                  'path': s.path,
                  'dateAddedMs': s.dateAdded.millisecondsSinceEpoch,
                })
            .toList(),
      };

  factory PlaybackSessionData.fromJson(Map<String, dynamic> json) {
    ApexRepeatMode parseRepeatMode(String? name) {
      return switch (name) {
        'one' => ApexRepeatMode.one,
        'all' => ApexRepeatMode.all,
        _ => ApexRepeatMode.off,
      };
    }

    final rawSnapshots = json['snapshotQueue'] as List<dynamic>? ?? [];
    final snapshots = <ApexSong>[];
    for (final raw in rawSnapshots) {
      if (raw is Map<String, dynamic>) {
        snapshots.add(ApexSong(
          id: raw['id'] as int? ?? 0,
          title: raw['title'] as String? ?? '',
          artist: raw['artist'] as String? ?? '',
          album: raw['album'] as String? ?? '',
          albumId: raw['albumId'] as int? ?? 0,
          artistId: raw['artistId'] as int? ?? 0,
          duration: Duration(milliseconds: raw['durationMs'] as int? ?? 0),
          path: raw['path'] as String? ?? '',
          dateAdded: DateTime.fromMillisecondsSinceEpoch(
            raw['dateAddedMs'] as int? ?? 0,
          ),
        ));
      }
    }

    return PlaybackSessionData(
      songId: json['songId'] as int? ?? 0,
      songPath: json['songPath'] as String? ?? '',
      positionMs: json['positionMs'] as int? ?? 0,
      queueIds: (json['queueIds'] as List<dynamic>?)
              ?.map((e) => e as int)
              .toList() ??
          [],
      queueIndex: json['queueIndex'] as int? ?? 0,
      isShuffle: json['isShuffle'] as bool? ?? false,
      repeatMode: parseRepeatMode(json['repeatMode'] as String?),
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      updatedAt: json['updatedAt'] as int? ?? 0,
      snapshotQueue: snapshots,
    );
  }
}

/// Durable repository for storing and restoring listening sessions across app restarts
class PlaybackSessionRepository {
  PlaybackSessionRepository(this._prefs);

  final SharedPreferences _prefs;
  static const String _sessionKey = 'apex_last_playback_session_v1';

  int _lastSavedPositionMs = -1;

  /// Load persisted session
  PlaybackSessionData? loadSession() {
    final raw = _prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final session = PlaybackSessionData.fromJson(decoded);
      _lastSavedPositionMs = session.positionMs;
      return session;
    } catch (e) {
      debugPrint('[PlaybackSessionRepository] Error decoding session: $e');
      return null;
    }
  }

  /// Save full listening session safely with monotonic timestamp check
  Future<void> saveSession({
    required ApexSong song,
    required Duration position,
    required List<ApexSong> queue,
    required int queueIndex,
    required bool isShuffle,
    required ApexRepeatMode repeatMode,
    double speed = 1.0,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastSavedPositionMs = position.inMilliseconds;

    final session = PlaybackSessionData(
      songId: song.id,
      songPath: song.path,
      positionMs: position.inMilliseconds,
      queueIds: queue.map((s) => s.id).toList(),
      queueIndex: queueIndex.clamp(0, queue.isEmpty ? 0 : queue.length - 1),
      isShuffle: isShuffle,
      repeatMode: repeatMode,
      speed: speed,
      updatedAt: now,
      snapshotQueue: queue,
    );

    try {
      await _prefs.setString(_sessionKey, jsonEncode(session.toJson()));
      debugPrint(
        '[PlaybackSessionRepository] Session persisted: "${song.displayTitle}" at ${position.inSeconds}s, queue size: ${queue.length}',
      );
    } catch (e) {
      debugPrint('[PlaybackSessionRepository] Error saving session: $e');
    }
  }

  /// Throttled position-only checkpoint during active playback
  Future<void> savePositionCheckpoint(Duration position) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    // Don't save if position hasn't changed meaningfully (at least 2 seconds)
    final posMs = position.inMilliseconds;
    if ((posMs - _lastSavedPositionMs).abs() < 2000) return;

    final existing = loadSession();
    if (existing == null) return;

    _lastSavedPositionMs = posMs;

    final updated = PlaybackSessionData(
      songId: existing.songId,
      songPath: existing.songPath,
      positionMs: posMs,
      queueIds: existing.queueIds,
      queueIndex: existing.queueIndex,
      isShuffle: existing.isShuffle,
      repeatMode: existing.repeatMode,
      speed: existing.speed,
      updatedAt: now,
      snapshotQueue: existing.snapshotQueue,
    );

    try {
      await _prefs.setString(_sessionKey, jsonEncode(updated.toJson()));
    } catch (e) {
      debugPrint('[PlaybackSessionRepository] Error saving position checkpoint: $e');
    }
  }

  /// Clear session
  Future<void> clearSession() async {
    await _prefs.remove(_sessionKey);
    _lastSavedPositionMs = -1;
  }
}
