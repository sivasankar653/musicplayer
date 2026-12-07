import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/song_model.dart';
import '../../../shared/providers/infrastructure_providers.dart';
import '../../player/player_provider.dart';
import '../models/lyrics_model.dart';
import '../parsers/lrc_parser.dart';
import '../repositories/lyrics_repository.dart';

enum LyricsStatus {
  initial,
  loading,
  loaded,
  notFound,
  error,
}

class LyricsState {
  const LyricsState({
    required this.status,
    this.lyrics,
    this.errorMessage,
    required this.songId,
    this.isWordKaraokeMode = true,
    this.timeOffset = Duration.zero,
  });

  final LyricsStatus status;
  final SongLyrics? lyrics;
  final String? errorMessage;
  final int songId;
  final bool isWordKaraokeMode;
  final Duration timeOffset;

  bool get hasLyrics =>
      status == LyricsStatus.loaded && lyrics != null && lyrics!.hasLyrics;

  bool get isSynchronized =>
      lyrics != null && lyrics!.syncType != LyricsSyncType.none;

  bool get supportsWordKaraoke =>
      lyrics != null && lyrics!.syncType == LyricsSyncType.word;

  LyricsState copyWith({
    LyricsStatus? status,
    SongLyrics? lyrics,
    String? errorMessage,
    int? songId,
    bool? isWordKaraokeMode,
    Duration? timeOffset,
  }) =>
      LyricsState(
        status: status ?? this.status,
        lyrics: lyrics ?? this.lyrics,
        errorMessage: errorMessage ?? this.errorMessage,
        songId: songId ?? this.songId,
        isWordKaraokeMode: isWordKaraokeMode ?? this.isWordKaraokeMode,
        timeOffset: timeOffset ?? this.timeOffset,
      );

  static const initial = LyricsState(
    status: LyricsStatus.initial,
    songId: -1,
  );
}

/// Provider for singleton LyricsRepository instance.
final lyricsRepositoryProvider = Provider<LyricsRepository>((ref) {
  return LyricsRepository();
});

/// Riverpod Notifier for managing current track lyrics lifecycle and caching.
class LyricsNotifier extends Notifier<LyricsState> {
  int _requestId = 0;
  ApexSong? _currentSong;

  @override
  LyricsState build() {
    // Watch current song from playback state
    final playbackAsync = ref.watch(playbackStateProvider);
    final song = playbackAsync.value?.song;

    if (song != null && (_currentSong == null || _currentSong!.id != song.id)) {
      _currentSong = song;
      // Trigger resolution asynchronously on song change
      Future.microtask(() => _resolveLyrics(song));
    } else if (song == null) {
      _currentSong = null;
      return LyricsState.initial;
    }

    return state;
  }

  Future<void> _resolveLyrics(ApexSong song, {bool forceRefresh = false}) async {
    final thisRequestId = ++_requestId;
    final repo = ref.read(lyricsRepositoryProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    final trackKey = repo.generateTrackKey(song);
    final savedOffsetMs = prefs.getInt('lyrics_offset_$trackKey') ??
        prefs.getInt('lyrics_offset_${song.id}') ??
        0;
    var timeOffset = Duration(milliseconds: savedOffsetMs);

    // 1. Instant check in local cache (memory / SQLite)
    if (!forceRefresh) {
      final cached = await repo.getCachedLyrics(song);
      if (thisRequestId != _requestId) return;

      if (cached != null && cached.hasLyrics) {
        if (cached.offsetMs != 0) {
          timeOffset = Duration(milliseconds: cached.offsetMs);
        }
        state = LyricsState(
          status: LyricsStatus.loaded,
          lyrics: cached,
          songId: song.id,
          timeOffset: timeOffset,
        );
        return;
      }
    }

    // 2. Set loading state while fetching from online provider
    state = LyricsState(
      status: LyricsStatus.loading,
      songId: song.id,
      timeOffset: timeOffset,
    );

    // 3. Asynchronously fetch from online provider
    try {
      final fetched = await repo.getLyrics(song, forceRefresh: forceRefresh);
      if (thisRequestId != _requestId) return;

      if (fetched != null && fetched.hasLyrics) {
        if (fetched.offsetMs != 0) {
          timeOffset = Duration(milliseconds: fetched.offsetMs);
        }
        state = LyricsState(
          status: LyricsStatus.loaded,
          lyrics: fetched,
          songId: song.id,
          timeOffset: timeOffset,
        );
      } else {
        state = LyricsState(
          status: LyricsStatus.notFound,
          songId: song.id,
          timeOffset: timeOffset,
        );
      }
    } catch (e) {
      if (thisRequestId != _requestId) return;
      state = LyricsState(
        status: LyricsStatus.error,
        errorMessage: e.toString(),
        songId: song.id,
        timeOffset: timeOffset,
      );
    }
  }

  /// Adjusts and persists the lyrics timing offset (delay or advance) for current song.
  Future<void> setTimingOffset(Duration offset) async {
    state = state.copyWith(timeOffset: offset);
    if (_currentSong != null) {
      final repo = ref.read(lyricsRepositoryProvider);
      final trackKey = repo.generateTrackKey(_currentSong!);
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setInt('lyrics_offset_${_currentSong!.id}', offset.inMilliseconds);
      await prefs.setInt('lyrics_offset_$trackKey', offset.inMilliseconds);
      await repo.updateTimingOffset(_currentSong!, offset);
    }
  }

  /// Bakes an existing timing offset into the cached LRC and resets `offset_ms`
  /// to zero so integrated file lyrics and app lyrics never double-shift.
  Future<void> resetOffsetAfterBake(
      ApexSong song, String bakedSyncedLyrics) async {
    final repo = ref.read(lyricsRepositoryProvider);
    final trackKey = repo.generateTrackKey(song);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove('lyrics_offset_${song.id}');
    await prefs.remove('lyrics_offset_$trackKey');

    final updated = await repo.bakeTimingOffset(song, bakedSyncedLyrics);
    if (state.songId == song.id && updated != null) {
      state = state.copyWith(
        lyrics: updated,
        timeOffset: Duration.zero,
      );
    }
  }

  /// Manually searches and assigns candidate lyrics to current track.
  Future<void> selectCandidate(SongLyrics candidate, ApexSong song) async {
    final repo = ref.read(lyricsRepositoryProvider);
    final trackKey = repo.generateTrackKey(song);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove('lyrics_offset_${song.id}');
    await prefs.remove('lyrics_offset_$trackKey');

    final assigned = SongLyrics(
      trackKey: trackKey,
      songId: song.id,
      title: candidate.title,
      artist: candidate.artist,
      album: candidate.album,
      plainLyrics: candidate.plainLyrics,
      syncedLyrics: candidate.syncedLyrics,
      lines: candidate.lines,
      syncType: candidate.syncType,
      provider: 'manual_${candidate.provider}',
      fetchedAt: DateTime.now(),
      hasLyrics: true,
      isTelugu: candidate.isTelugu,
      offsetMs: 0,
    );

    await repo.saveLyrics(assigned);
    state = LyricsState(
      status: LyricsStatus.loaded,
      lyrics: assigned,
      songId: song.id,
      timeOffset: Duration.zero,
    );
  }

  /// Forces an online re-fetch for the current track.
  void retry() {
    if (_currentSong != null) {
      _resolveLyrics(_currentSong!, forceRefresh: true);
    }
  }

  /// Toggles word-by-word karaoke mode vs line mode when word timings exist.
  void toggleWordKaraoke() {
    state = state.copyWith(isWordKaraokeMode: !state.isWordKaraokeMode);
  }

  /// Manually sets custom/edited lyrics (supports plain text or synced LRC).
  Future<void> setCustomLyrics({
    required ApexSong song,
    required String rawContent,
  }) async {
    final repo = ref.read(lyricsRepositoryProvider);
    final key = repo.generateTrackKey(song);
    final parsed = LrcParser.parse(
      rawContent: rawContent,
      trackKey: key,
      songId: song.id,
      title: song.displayTitle,
      artist: song.displayArtist,
      album: song.displayAlbum,
      provider: 'manual_custom',
      rawPlainLyrics: rawContent,
    );

    await repo.saveLyrics(parsed);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove('lyrics_offset_${song.id}');
    await prefs.remove('lyrics_offset_$key');
    state = LyricsState(
      status: parsed.hasLyrics ? LyricsStatus.loaded : LyricsStatus.notFound,
      lyrics: parsed.hasLyrics ? parsed : null,
      songId: song.id,
      timeOffset: Duration.zero,
    );
  }

  /// Deletes saved lyrics for this song (resets to notFound).
  Future<void> deleteLyrics(ApexSong song) async {
    final repo = ref.read(lyricsRepositoryProvider);
    final key = repo.generateTrackKey(song);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove('lyrics_offset_${song.id}');
    await prefs.remove('lyrics_offset_$key');
    await repo.deleteLyricsForSong(song);
    state = LyricsState(
      status: LyricsStatus.notFound,
      songId: song.id,
      timeOffset: Duration.zero,
    );
  }
}

final lyricsProvider = NotifierProvider<LyricsNotifier, LyricsState>(() {
  return LyricsNotifier();
});
