import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../audio/audio_handler.dart';
import '../../data/models/song_model.dart';
import '../../data/database/dao/history_dao.dart';
import '../../shared/providers/infrastructure_providers.dart';

import '../library/library_provider.dart';

// ─── Playback state stream ─────────────────────────────────────────────────────

final playbackStateProvider = StreamProvider<ApexPlaybackState>((ref) {
  final handler = ref.watch(audioHandlerProvider);
  return handler.playbackStateStream;
});

final currentSongProvider = Provider<ApexSong?>((ref) {
  return ref.watch(playbackStateProvider).when(
    data: (s) => s.song,
    loading: () => null,
    error: (_, _) => null,
  );
});

final isPlayingProvider = Provider<bool>((ref) {
  return ref.watch(playbackStateProvider).when(
    data: (s) => s.isPlaying,
    loading: () => false,
    error: (_, _) => false,
  );
});

final positionProvider = StreamProvider<Duration>((ref) {
  return ref.watch(audioHandlerProvider).positionStream;
});

final durationProvider = StreamProvider<Duration?>((ref) {
  return ref.watch(audioHandlerProvider).durationStream;
});

final recentlyPlayedSongsProvider = FutureProvider<List<ApexSong>>((ref) async {
  final historyDao = ref.watch(historyDaoProvider);
  final allSongsAsync = ref.watch(allSongsProvider);
  final allSongs = allSongsAsync.asData?.value ?? [];
  if (allSongs.isEmpty) return [];

  final recentIds = await historyDao.getRecentlyPlayedIds(limit: 15);
  if (recentIds.isEmpty) {
    final sorted = List<ApexSong>.from(allSongs)
      ..sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
    return sorted.take(15).toList();
  }

  final songMap = {for (final s in allSongs) s.id: s};
  final recentSongs = <ApexSong>[];
  for (final id in recentIds) {
    final s = songMap[id];
    if (s != null) recentSongs.add(s);
  }
  return recentSongs;
});

final playCountsProvider = FutureProvider<Map<int, int>>((ref) async {
  final historyDao = ref.watch(historyDaoProvider);
  return historyDao.getPlayCounts();
});

final mostPlayedSongsProvider =
    FutureProvider<List<({ApexSong song, int playCount})>>((ref) async {
  final playCounts = await ref.watch(playCountsProvider.future);
  final allSongsAsync = ref.watch(allSongsProvider);
  final allSongs = allSongsAsync.asData?.value ?? [];
  if (allSongs.isEmpty || playCounts.isEmpty) return [];

  final songMap = {for (final s in allSongs) s.id: s};
  final entries = playCounts.entries
      .where((e) => e.value > 0 && songMap.containsKey(e.key))
      .toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  return entries
      .take(15)
      .map((e) => (song: songMap[e.key]!, playCount: e.value))
      .toList();
});

// ─── Player actions notifier ──────────────────────────────────────────────────

class PlayerNotifier extends Notifier<void> {
  ApexAudioHandler get _handler => ref.read(audioHandlerProvider);
  HistoryDao get _historyDao => ref.read(historyDaoProvider);

  @override
  void build() {}

  Future<void> playSongs(List<ApexSong> songs, {int startIndex = 0}) async {
    await _handler.playSongs(songs, startIndex: startIndex);
    final song = songs[startIndex];
    await _historyDao.recordPlay(song.id);
    ref.invalidate(recentlyPlayedSongsProvider);
    ref.invalidate(playCountsProvider);
  }

  Future<void> playSong(ApexSong song) async {
    await _handler.playSong(song);
    await _historyDao.recordPlay(song.id);
    ref.invalidate(recentlyPlayedSongsProvider);
    ref.invalidate(playCountsProvider);
  }

  Future<void> play() => _handler.play();
  Future<void> pause() => _handler.pause();
  Future<void> stop() => _handler.stop();

  Future<void> togglePlayPause() async {
    if (_handler.isPlaying) {
      await _handler.pause();
    } else {
      await _handler.play();
    }
  }

  Future<void> seekTo(Duration position) => _handler.seek(position);
  Future<void> next() async {
    await _handler.skipToNext();
    final song = _handler.currentSong;
    if (song != null) {
      await _historyDao.recordPlay(song.id);
      ref.invalidate(recentlyPlayedSongsProvider);
      ref.invalidate(playCountsProvider);
    }
  }

  Future<void> previous() async {
    await _handler.skipToPrevious();
    final song = _handler.currentSong;
    if (song != null) {
      await _historyDao.recordPlay(song.id);
      ref.invalidate(recentlyPlayedSongsProvider);
      ref.invalidate(playCountsProvider);
    }
  }

  Future<void> toggleShuffle() => _handler.toggleShuffle();
  void cycleRepeat() => _handler.cycleRepeatMode();

  Future<void> skipToQueueIndex(int index) => skipToIndex(index);
  Future<void> skipToIndex(int index) async {
    await _handler.skipToIndex(index);
    final song = _handler.currentSong;
    if (song != null) {
      await _historyDao.recordPlay(song.id);
      ref.invalidate(recentlyPlayedSongsProvider);
      ref.invalidate(playCountsProvider);
    }
  }
  Future<void> removeFromQueue(int index) => _handler.removeFromQueue(index);
  Future<void> reorderQueue(int oldIdx, int newIdx) =>
      _handler.reorderQueue(oldIdx, newIdx);
  Future<void> clearQueue() => _handler.clearQueue();

  Future<void> addToQueue(ApexSong song) => _handler.addToQueue(song);
  Future<void> playNext(ApexSong song) => _handler.playNext(song);

  Future<void> setSpeed(double speed) async {
    final cleanSpeed = ((speed.clamp(0.5, 2.0)) * 20).round() / 20.0;
    ref.read(playbackSpeedProvider.notifier).state = cleanSpeed;
    await ref
        .read(sharedPreferencesProvider)
        .setDouble('playback_speed', cleanSpeed);
    await _handler.setSpeed(cleanSpeed);
  }
}

final playerProvider = NotifierProvider<PlayerNotifier, void>(PlayerNotifier.new);

final playbackSpeedProvider = StateProvider<double>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return (prefs.getDouble('playback_speed') ?? 1.0).clamp(0.5, 2.0);
});

class SleepTimerNotifier extends Notifier<Duration?> {
  Timer? _timer;

  @override
  Duration? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  void start(Duration duration) {
    _timer?.cancel();
    if (duration <= Duration.zero) {
      state = null;
      return;
    }
    state = duration;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = state;
      if (current == null || current.inSeconds <= 1) {
        _timer?.cancel();
        _timer = null;
        state = null;
        ref.read(audioHandlerProvider).pause();
      } else {
        state = current - const Duration(seconds: 1);
      }
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    state = null;
  }
}

final sleepTimerProvider =
    NotifierProvider<SleepTimerNotifier, Duration?>(SleepTimerNotifier.new);

// ─── Favorites ─────────────────────────────────────────────────────────────────

class FavoritesNotifier extends AsyncNotifier<Set<int>> {
  @override
  Future<Set<int>> build() {
    return ref.watch(favoritesDaoProvider).getAllFavoriteIds();
  }

  Future<void> toggle(int songId) async {
    final dao = ref.read(favoritesDaoProvider);
    await dao.toggleFavorite(songId);
    ref.invalidateSelf();
  }

  bool isFavorite(int songId) {
    return state.when(
      data: (ids) => ids.contains(songId),
      loading: () => false,
      error: (_, _) => false,
    );
  }
}

final favoritesProvider =
    AsyncNotifierProvider<FavoritesNotifier, Set<int>>(FavoritesNotifier.new);

/// Validates and ensures the restored playback session aligns with active media store
final sessionRestorationProvider = FutureProvider<void>((ref) async {
  final allSongsAsync = ref.watch(allSongsProvider);
  final allSongs = allSongsAsync.asData?.value;
  if (allSongs == null || allSongs.isEmpty) return;

  final handler = ref.read(audioHandlerProvider);
  final sessionRepo = ref.read(playbackSessionRepositoryProvider);

  // If already playing audio, don't interrupt active playback
  if (handler.isPlaying) return;

  final session = sessionRepo.loadSession();
  if (session == null) return;

  // Validate queue entries against active library
  final songMap = {for (final s in allSongs) s.id: s};
  final validQueue = <ApexSong>[];
  for (final id in session.queueIds) {
    final s = songMap[id];
    if (s != null) validQueue.add(s);
  }

  if (validQueue.isEmpty && session.snapshotQueue.isNotEmpty) {
    validQueue.addAll(session.snapshotQueue);
  }

  if (validQueue.isEmpty) return;

  int validIndex = session.queueIndex.clamp(0, validQueue.length - 1);
  final matchingIdx = validQueue.indexWhere((s) => s.id == session.songId);
  if (matchingIdx != -1) validIndex = matchingIdx;

  if (handler.currentSong == null) {
    await handler.restoreSession(
      queue: validQueue,
      queueIndex: validIndex,
      position: Duration(milliseconds: session.positionMs),
      shuffle: session.isShuffle,
      repeatMode: session.repeatMode,
    );
  }
});
