import 'dart:async';
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../../../data/database/apex_database.dart';
import '../../../data/models/song_model.dart';
import '../models/lyrics_model.dart';
import '../parsers/lrc_parser.dart';
import '../providers/lrclib_provider.dart';
import '../providers/lyrics_provider.dart';
import '../providers/secondary_provider.dart';
import '../utils/telugu_lyrics_matcher.dart';
import 'local_lyrics_provider.dart';

/// Repository for orchestrating lyrics lookup, caching, and manual searches.
class LyricsRepository {
  LyricsRepository({
    ApexDatabase? database,
    LyricsProvider? primaryProvider,
    LyricsProvider? secondaryProvider,
    LocalLyricsProvider? localLyricsProvider,
  })  : _database = database ?? ApexDatabase.instance,
        _primaryProvider = primaryProvider ?? LrclibProvider(),
        _secondaryProvider = secondaryProvider ?? SecondaryLyricsProvider(),
        _localLyricsProvider = localLyricsProvider ?? const LocalLyricsProvider();

  final ApexDatabase _database;
  final LyricsProvider _primaryProvider;
  final LyricsProvider _secondaryProvider;
  final LocalLyricsProvider _localLyricsProvider;

  /// In-memory cache for ultra-fast frame-rate access without touching SQLite repeatedly
  final Map<String, SongLyrics> _memoryCache = {};

  /// Generates a stable key for identifying a song's lyrics.
  String generateTrackKey(ApexSong song) {
    final cTitle = TeluguLyricsMatcher.cleanTitle(song.title).toLowerCase();
    final cArtist = TeluguLyricsMatcher.cleanArtist(song.artist).toLowerCase();
    if (song.id > 0) {
      return '${song.id}_${cTitle}_$cArtist';
    }
    return '${cTitle}_${cArtist}_${song.duration.inSeconds}';
  }

  /// Checks local SQLite & memory cache immediately (zero network delay).
  Future<SongLyrics?> getCachedLyrics(ApexSong song) async {
    final key = generateTrackKey(song);

    // 1. Memory cache check (only if it has valid lyrics)
    if (_memoryCache.containsKey(key)) {
      final mem = _memoryCache[key]!;
      if (mem.hasLyrics) return mem;
    }
    if (song.id > 0 && _memoryCache.containsKey('song_${song.id}')) {
      final mem = _memoryCache['song_${song.id}']!;
      if (mem.hasLyrics) return mem;
    }

    // 2. Database check (checks track_key AND song_id so user-applied lyrics are NEVER overwritten by embedded file tags)
    try {
      final db = await _database.database;
      final List<Map<String, dynamic>> results;
      if (song.id > 0) {
        results = await db.query(
          'lyrics_cache',
          where: 'track_key = ? OR song_id = ?',
          whereArgs: [key, song.id],
          orderBy: 'fetched_at DESC',
          limit: 1,
        );
      } else {
        results = await db.query(
          'lyrics_cache',
          where: 'track_key = ?',
          whereArgs: [key],
          limit: 1,
        );
      }

      if (results.isNotEmpty) {
        final lyrics = SongLyrics.fromMap(results.first);
        _memoryCache[key] = lyrics;
        if (song.id > 0) _memoryCache['song_${song.id}'] = lyrics;
        if (lyrics.hasLyrics) return lyrics;
        // If explicitly deleted by user, don't fallback to embedded
        if (lyrics.provider == 'deleted') return null;
      }
    } catch (_) {}

    // 3. Fallback to local companion / embedded file check if no saved/applied lyrics exist in DB
    try {
      final localLyrics = await _localLyricsProvider.getLocalOrEmbeddedLyrics(song);
      if (localLyrics != null && localLyrics.hasLyrics) {
        _memoryCache[key] = localLyrics;
        if (song.id > 0) _memoryCache['song_${song.id}'] = localLyrics;
        // Cache to DB with embedded provider so it's persisted
        await _saveToDb(localLyrics);
        return localLyrics;
      }
    } catch (_) {}

    return null;
  }

  /// Full lyrics resolution workflow:
  /// 1. Check local SQLite cache for previously saved/applied positive lyrics
  /// 2. If none, check local companion (.lrc/.txt) or embedded file tags (zero network delay)
  /// 3. Query LRCLIB (primary)
  /// 4. Query Secondary provider (Lyrica)
  /// 5. Cache result and return
  Future<SongLyrics?> getLyrics(ApexSong song, {bool forceRefresh = false}) async {
    final key = generateTrackKey(song);

    if (!forceRefresh) {
      // Check memory cache
      if (_memoryCache.containsKey(key)) {
        final mem = _memoryCache[key]!;
        if (mem.hasLyrics) return mem;
      }
      if (song.id > 0 && _memoryCache.containsKey('song_${song.id}')) {
        final mem = _memoryCache['song_${song.id}']!;
        if (mem.hasLyrics) return mem;
      }

      // Check SQLite cache for saved lyrics (matches track_key OR song_id)
      try {
        final db = await _database.database;
        final List<Map<String, dynamic>> results;
        if (song.id > 0) {
          results = await db.query(
            'lyrics_cache',
            where: 'track_key = ? OR song_id = ?',
            whereArgs: [key, song.id],
            orderBy: 'fetched_at DESC',
            limit: 1,
          );
        } else {
          results = await db.query(
            'lyrics_cache',
            where: 'track_key = ?',
            whereArgs: [key],
            limit: 1,
          );
        }

        if (results.isNotEmpty) {
          final cached = SongLyrics.fromMap(results.first);
          _memoryCache[key] = cached;
          if (song.id > 0) _memoryCache['song_${song.id}'] = cached;
          if (cached.hasLyrics) return cached;
          // If intentionally deleted by user, do not resurrect embedded lyrics
          if (cached.provider == 'deleted') return null;
        }
      } catch (_) {}

      // Check local companion / embedded file only if no saved entry exists
      try {
        final localLyrics = await _localLyricsProvider.getLocalOrEmbeddedLyrics(song);
        if (localLyrics != null && localLyrics.hasLyrics) {
          _memoryCache[key] = localLyrics;
          if (song.id > 0) _memoryCache['song_${song.id}'] = localLyrics;
          await _saveToDb(localLyrics);
          return localLyrics;
        }
      } catch (_) {}
    }

    SongLyrics? result;

  // 2. Fetch from Primary provider (LRCLIB)
  try {
    result = await _primaryProvider.getLyrics(song);
  } catch (_) {}

    // 3. Fallback to Secondary provider (Lyrica)
    if (result == null || !result.hasLyrics) {
      try {
        result = await _secondaryProvider.getLyrics(song);
      } catch (_) {}
    }

    if (result != null && result.hasLyrics) {
      await saveLyrics(result);
      return result;
    }

    // Double-check SQLite before writing negative cache to avoid wiping existing positive lyrics
    try {
      final db = await _database.database;
      final existing = await db.query(
        'lyrics_cache',
        where: '(track_key = ? OR (song_id = ? AND song_id > 0)) AND has_lyrics = 1',
        whereArgs: [key, song.id],
        orderBy: 'fetched_at DESC',
        limit: 1,
      );
      if (existing.isNotEmpty) {
        final cached = SongLyrics.fromMap(existing.first);
        _memoryCache[key] = cached;
        if (song.id > 0) _memoryCache['song_${song.id}'] = cached;
        return cached;
      }
    } catch (_) {}

    // Record negative cache entry to prevent hammering online APIs
    final empty = SongLyrics.empty(
      trackKey: key,
      songId: song.id,
      title: song.title,
      artist: song.artist,
    );
    _memoryCache[key] = empty;
    await _saveToDb(empty);

    return null;
  }

  /// Persists lyrics to SQLite and memory cache.
  Future<void> saveLyrics(SongLyrics lyrics) async {
    _memoryCache[lyrics.trackKey] = lyrics;
    if (lyrics.songId > 0) {
      _memoryCache['song_${lyrics.songId}'] = lyrics;
    }
    await _saveToDb(lyrics);
  }

  /// Updates timing offset in memory cache and database
  Future<void> updateTimingOffset(ApexSong song, Duration offset) async {
    final key = generateTrackKey(song);
    if (_memoryCache.containsKey(key)) {
      _memoryCache[key] = _memoryCache[key]!.copyWith(offsetMs: offset.inMilliseconds);
    }
    if (song.id > 0 && _memoryCache.containsKey('song_${song.id}')) {
      _memoryCache['song_${song.id}'] =
          _memoryCache['song_${song.id}']!.copyWith(offsetMs: offset.inMilliseconds);
    }
    try {
      final db = await _database.database;
      await db.update(
        'lyrics_cache',
        {'offset_ms': offset.inMilliseconds},
        where: 'track_key = ? OR (song_id = ? AND song_id > 0)',
        whereArgs: [key, song.id],
      );
    } catch (_) {}
  }

  /// Replaces cached synced lyrics with [bakedSyncedLyrics] (which already has
  /// the timing offset baked into timestamps) and resets `offset_ms` to 0 so
  /// the offset is never applied twice.
  Future<SongLyrics?> bakeTimingOffset(
      ApexSong song, String bakedSyncedLyrics) async {
    final key = generateTrackKey(song);
    final parsed = LrcParser.parse(
      rawContent: bakedSyncedLyrics,
      trackKey: key,
      songId: song.id,
      title: song.title,
      artist: song.artist,
      album: song.album,
      provider: 'baked',
    ).copyWith(offsetMs: 0);

    if (_memoryCache.containsKey(key)) {
      _memoryCache[key] = _memoryCache[key]!.copyWith(
        syncedLyrics: bakedSyncedLyrics,
        lines: parsed.lines,
        offsetMs: 0,
      );
    }
    if (song.id > 0 && _memoryCache.containsKey('song_${song.id}')) {
      _memoryCache['song_${song.id}'] =
          _memoryCache['song_${song.id}']!.copyWith(
        syncedLyrics: bakedSyncedLyrics,
        lines: parsed.lines,
        offsetMs: 0,
      );
    }
    try {
      final db = await _database.database;
      await db.update(
        'lyrics_cache',
        {
          'synced_lyrics': bakedSyncedLyrics,
          'lines': jsonEncode(parsed.lines.map((l) => l.toMap()).toList()),
          'offset_ms': 0,
        },
        where: 'track_key = ? OR (song_id = ? AND song_id > 0)',
        whereArgs: [key, song.id],
      );
    } catch (_) {}
    return _memoryCache['song_${song.id}'] ?? _memoryCache[key] ?? parsed;
  }

  /// Deletes saved lyrics for a song from memory cache and SQLite.
  /// Records a deletion marker so embedded file lyrics do not resurrect automatically.
  Future<void> deleteLyricsForSong(ApexSong song) async {
    final key = generateTrackKey(song);
    _memoryCache.remove(key);
    if (song.id > 0) {
      _memoryCache.remove('song_${song.id}');
    }
    try {
      final db = await _database.database;
      final deletedMarker = SongLyrics.empty(
        trackKey: key,
        songId: song.id,
        title: song.title,
        artist: song.artist,
      ).copyWith(provider: 'deleted');
      await db.insert(
        'lyrics_cache',
        deletedMarker.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  /// Searches online providers for candidate lyrics.
  Future<List<SongLyrics>> search(String query, {ApexSong? targetSong}) async {
    try {
      final results = await _primaryProvider.search(query, targetSong: targetSong);
      if (results.isNotEmpty) return results;

      return await _secondaryProvider.search(query, targetSong: targetSong);
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveToDb(SongLyrics lyrics) async {
    try {
      final db = await _database.database;
      await db.insert(
        'lyrics_cache',
        lyrics.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }
}
