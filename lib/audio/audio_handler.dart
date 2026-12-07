import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';
import '../data/models/song_model.dart';
import '../data/repositories/custom_artwork_store.dart';
import '../data/repositories/playback_session_repository.dart';
import 'audio_effects_service.dart';

/// Repeat mode — prefixed to avoid clash with Flutter's RepeatMode
enum ApexRepeatMode { off, one, all }

/// Combined playback state for UI
class ApexPlaybackState {
  const ApexPlaybackState({
    required this.song,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.repeatMode,
    required this.shuffleEnabled,
    required this.queue,
    required this.queueIndex,
    required this.buffering,
  });

  final ApexSong? song;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final ApexRepeatMode repeatMode;
  final bool shuffleEnabled;
  final List<ApexSong> queue;
  final int queueIndex;
  final bool buffering;

  bool get hasPrevious => queueIndex > 0;
  bool get hasNext => queueIndex < queue.length - 1;

  static const empty = ApexPlaybackState(
    song: null,
    isPlaying: false,
    position: Duration.zero,
    duration: Duration.zero,
    repeatMode: ApexRepeatMode.off,
    shuffleEnabled: false,
    queue: [],
    queueIndex: -1,
    buffering: false,
  );
}

class ApexAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player = AudioPlayer();

  final BehaviorSubject<List<ApexSong>> _queue = BehaviorSubject.seeded([]);
  final BehaviorSubject<int> _queueIndex = BehaviorSubject.seeded(-1);
  final BehaviorSubject<ApexRepeatMode> _repeatMode =
      BehaviorSubject.seeded(ApexRepeatMode.off);
  final BehaviorSubject<bool> _shuffle = BehaviorSubject.seeded(false);

  static const _focusChannel = MethodChannel('com.apex.musicplayer/audio_focus');

  List<ApexSong> _originalQueue = [];
  int _currentLoadId = 0;
  int _consecutiveErrors = 0;
  bool _pausedByInterruption = false;
  PlaybackSessionRepository? _sessionRepo;
  Timer? _checkpointTimer;

  void attachSessionRepository(PlaybackSessionRepository repo) {
    _sessionRepo = repo;
    _checkpointSession();
  }

  void _checkpointSession({Duration? position}) {
    final song = currentSong;
    if (song == null || _sessionRepo == null) return;
    _sessionRepo!.saveSession(
      song: song,
      position: position ?? _player.position,
      queue: _queue.value,
      queueIndex: _queueIndex.value,
      isShuffle: _shuffle.value,
      repeatMode: _repeatMode.value,
      speed: _player.speed,
    );
  }

  // Public streams
  Stream<List<ApexSong>> get queueStream => _queue.stream;
  Stream<int> get queueIndexStream => _queueIndex.stream;
  Stream<ApexRepeatMode> get repeatModeStream => _repeatMode.stream;
  Stream<bool> get shuffleStream => _shuffle.stream;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<bool> get playingStream => _player.playingStream;

  List<ApexSong> get currentQueue => _queue.value;
  ApexSong? get currentSong =>
      _queueIndex.value >= 0 && _queueIndex.value < _queue.value.length
          ? _queue.value[_queueIndex.value]
          : null;
  int get currentIndex => _queueIndex.value;
  bool get isPlaying => _player.playing;
  bool get isShuffleEnabled => _shuffle.value;
  ApexRepeatMode get currentRepeatMode => _repeatMode.value;
  Duration get currentPosition => _player.position;
  Duration get currentDuration => _player.duration ?? Duration.zero;
  int? get androidAudioSessionId => _player.androidAudioSessionId;

  /// Combined state stream for UI (only emits when track, play/pause, queue, buffering, or mode changes)
  Stream<ApexPlaybackState> get playbackStateStream => Rx.combineLatest6(
        _queue.stream,
        _queueIndex.stream,
        _player.playingStream,
        _player.playerStateStream,
        _repeatMode.stream,
        _shuffle.stream,
        (queue, index, playing, playerState, repeatMode, shuffle) =>
            ApexPlaybackState(
          song: index >= 0 && index < queue.length ? queue[index] : null,
          isPlaying: playing,
          position: _player.position,
          duration: _player.duration ?? Duration.zero,
          repeatMode: repeatMode,
          shuffleEnabled: shuffle,
          queue: queue,
          queueIndex: index,
          buffering:
              playerState.processingState == ProcessingState.buffering ||
                  playerState.processingState == ProcessingState.loading,
        ),
      );

  ApexAudioHandler({PlaybackSessionRepository? sessionRepository})
      : _sessionRepo = sessionRepository {
    _init();
  }

  Future<void> _init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    session.interruptionEventStream.listen((event) async {
      if (event.begin) {
        switch (event.type) {
          case AudioInterruptionType.duck:
            _player.setVolume(0.3);
            break;
          case AudioInterruptionType.pause:
            if (_player.playing) {
              _pausedByInterruption = true;
              await pause();
            }
            break;
          case AudioInterruptionType.unknown:
            // Do NOT pause on recents swipe, but DO pause if a phone/VoIP call is active.
            final canPlay = await _canPlayDuringCallCheck();
            if (!canPlay && _player.playing) {
              _pausedByInterruption = true;
              await pause();
            }
            break;
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            _player.setVolume(1.0);
            break;
          case AudioInterruptionType.pause:
            if (_pausedByInterruption) {
              _pausedByInterruption = false;
              await play();
            }
            break;
          case AudioInterruptionType.unknown:
            break;
        }
      }
    });

    session.becomingNoisyEventStream.listen((_) => pause());

    _player.androidAudioSessionIdStream.listen((sessionId) {
      if (sessionId != null && sessionId > 0) {
        AudioEffectsService().attachAudioSession(sessionId);
      }
    });

    _player.playbackEventStream.listen(
      (_) => _broadcastState(),
      onError: (Object e, StackTrace st) {},
    );

    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) _onTrackCompleted();
    });

    // Periodic 4-second checkpoint of playback position during active playback
    _checkpointTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_player.playing && currentSong != null && _sessionRepo != null) {
        _sessionRepo!.savePositionCheckpoint(_player.position);
      }
    });
  }

  /// Restore listening session without starting playback automatically
  Future<void> restoreSession({
    required List<ApexSong> queue,
    required int queueIndex,
    required Duration position,
    required bool shuffle,
    required ApexRepeatMode repeatMode,
  }) async {
    if (queue.isEmpty) return;
    final safeIndex = queueIndex.clamp(0, queue.length - 1);
    final song = queue[safeIndex];

    _originalQueue = List.from(queue);
    _queue.add(queue);
    _queueIndex.add(safeIndex);
    _shuffle.add(shuffle);
    _repeatMode.add(repeatMode);

    try {
      Uri uri;
      if (song.path.startsWith('content://') ||
          song.path.startsWith('http://') ||
          song.path.startsWith('https://') ||
          song.path.startsWith('file://')) {
        uri = Uri.parse(song.path);
      } else {
        uri = Uri.file(song.path);
      }

      await _player.setAudioSource(
        AudioSource.uri(uri),
        initialPosition: position,
      );
      _updateMediaItem(song);
      _broadcastState();
      debugPrint('[ApexAudioHandler] Restored listening session: "${song.displayTitle}" at ${position.inSeconds}s (paused ready to play)');
    } catch (e) {
      debugPrint('[ApexAudioHandler] Error restoring audio source: $e');
    }
  }

  // ─── Playback control ─────────────────────────────────────────────────────

  Future<bool> _canPlayDuringCallCheck() async {
    try {
      return (await _focusChannel.invokeMethod<bool>('canPlayAudio')) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<bool> _requestAudioFocusOrNotify() async {
    try {
      final canPlay = await _canPlayDuringCallCheck();
      final session = await AudioSession.instance;
      final granted = canPlay && await session.setActive(true);
      if (!granted) {
        if (_player.playing) {
          await _player.pause();
        }
        _broadcastState();
        try {
          await _focusChannel.invokeMethod('showAudioFocusDeniedToast');
        } catch (_) {}
        return false;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> play() async {
    if (!await _requestAudioFocusOrNotify()) return;
    _pausedByInterruption = false;
    if (_player.audioSource == null && currentSong != null) {
      await _loadAndPlay(currentSong!, loadId: ++_currentLoadId);
      return;
    }
    await _player.play();
    _broadcastState();
    _checkpointSession();
  }

  @override
  Future<void> pause() async {
    _pausedByInterruption = false;
    await _player.pause();
    _broadcastState();
    _checkpointSession();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _broadcastState();
    _checkpointSession();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _checkpointSession();
  }

  @override
  Future<void> skipToNext() => _skipToNext();

  @override
  Future<void> skipToPrevious() => _skipToPrevious();

  @override
  Future<void> setSpeed(double speed) async {
    await _player.setSpeed(speed.clamp(0.5, 2.0));
    _broadcastState();
    _checkpointSession();
  }

  // ─── Queue management ─────────────────────────────────────────────────────

  Future<void> playSongs(List<ApexSong> songs, {int startIndex = 0}) async {
    if (songs.isEmpty) return;
    final loadId = ++_currentLoadId;
    _consecutiveErrors = 0;
    _originalQueue = List.from(songs);
    List<ApexSong> playQueue = List.from(songs);

    if (_shuffle.value) {
      playQueue = _shuffleQueue(playQueue, startIndex);
      startIndex = 0;
    }

    final safeIndex = startIndex.clamp(0, playQueue.length - 1);
    _queue.add(playQueue);
    _queueIndex.add(safeIndex);
    final songToPlay = playQueue[safeIndex];
    _updateMediaItem(songToPlay);
    _checkpointSession(position: Duration.zero);
    await _loadAndPlay(songToPlay, loadId: loadId);
  }

  Future<void> playSong(ApexSong song) async => playSongs([song]);

  Future<void> playNext(ApexSong song) async {
    final queue = List<ApexSong>.from(_queue.value);
    final insertAt = (_queueIndex.value + 1).clamp(0, queue.length);
    queue.insert(insertAt, song);
    _queue.add(queue);
    _checkpointSession();
  }

  Future<void> addToQueue(ApexSong song) async {
    final queue = List<ApexSong>.from(_queue.value);
    queue.add(song);
    _queue.add(queue);
    _checkpointSession();
  }

  Future<void> removeFromQueue(int index) async {
    final queue = List<ApexSong>.from(_queue.value);
    if (index < 0 || index >= queue.length) return;
    queue.removeAt(index);
    _queue.add(queue);

    final current = _queueIndex.value;
    if (index < current) {
      _queueIndex.add(current - 1);
      _checkpointSession();
    } else if (index == current && queue.isNotEmpty) {
      final newIndex = current.clamp(0, queue.length - 1);
      _queueIndex.add(newIndex);
      _checkpointSession(position: Duration.zero);
      await _loadAndPlay(queue[newIndex]);
    } else {
      _checkpointSession();
    }
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    final queue = List<ApexSong>.from(_queue.value);
    if (oldIndex < newIndex) newIndex--;
    final song = queue.removeAt(oldIndex);
    queue.insert(newIndex, song);
    _queue.add(queue);

    final current = _queueIndex.value;
    if (oldIndex == current) {
      _queueIndex.add(newIndex);
    } else if (oldIndex < current && newIndex >= current) {
      _queueIndex.add(current - 1);
    } else if (oldIndex > current && newIndex <= current) {
      _queueIndex.add(current + 1);
    }
    _checkpointSession();
  }

  Future<void> clearQueue() async {
    await stop();
    _queue.add([]);
    _queueIndex.add(-1);
    _checkpointSession();
  }

  Future<void> skipToIndex(int index) async {
    final queue = _queue.value;
    if (index < 0 || index >= queue.length) return;
    final loadId = ++_currentLoadId;
    _consecutiveErrors = 0;
    _queueIndex.add(index);
    final song = queue[index];
    _updateMediaItem(song);
    _checkpointSession(position: Duration.zero);
    await _loadAndPlay(song, loadId: loadId);
  }

  // ─── Shuffle / Repeat ─────────────────────────────────────────────────────

  Future<void> toggleShuffle() async {
    final newShuffle = !_shuffle.value;
    _shuffle.add(newShuffle);

    if (newShuffle) {
      final current = currentSong;
      final shuffled = _shuffleQueue(List.from(_originalQueue), -1);
      if (current != null) {
        shuffled.remove(current);
        shuffled.insert(0, current);
      }
      _queue.add(shuffled);
      _queueIndex.add(0);
    } else {
      final current = currentSong;
      _queue.add(List.from(_originalQueue));
      if (current != null) {
        final idx = _originalQueue.indexOf(current);
        _queueIndex.add(idx >= 0 ? idx : 0);
      }
    }
    _broadcastState();
    _checkpointSession();
  }

  void cycleRepeatMode() {
    final next = switch (_repeatMode.value) {
      ApexRepeatMode.off => ApexRepeatMode.all,
      ApexRepeatMode.all => ApexRepeatMode.one,
      ApexRepeatMode.one => ApexRepeatMode.off,
    };
    _repeatMode.add(next);
    _broadcastState();
    _checkpointSession();
  }

  // ─── Private helpers ──────────────────────────────────────────────────────

  Future<void> _loadAndPlay(ApexSong song, {int? loadId}) async {
    final thisLoadId = loadId ?? ++_currentLoadId;
    try {
      Uri uri;
      if (song.path.startsWith('content://') ||
          song.path.startsWith('http://') ||
          song.path.startsWith('https://') ||
          song.path.startsWith('file://')) {
        uri = Uri.parse(song.path);
      } else {
        uri = Uri.file(song.path);
      }

      debugPrint('[ApexAudioHandler] Loading track: "${song.displayTitle}" at $uri (loadId: $thisLoadId)');

      // Cancel or pause previous audio stream before mounting new source
      if (_player.playing) {
        await _player.pause();
      }

      if (thisLoadId != _currentLoadId) {
        debugPrint('[ApexAudioHandler] Request $thisLoadId was superseded by $_currentLoadId');
        return;
      }

      await _player.setAudioSource(AudioSource.uri(uri));

      if (thisLoadId != _currentLoadId) {
        debugPrint('[ApexAudioHandler] Superseded before playback started ($thisLoadId vs $_currentLoadId)');
        return;
      }

      if (!await _requestAudioFocusOrNotify()) return;

      await _player.play();
      _consecutiveErrors = 0;
      _broadcastState();
      _checkpointSession();
    } catch (e, st) {
      debugPrint('[ApexAudioHandler] Error loading track "${song.displayTitle}": $e\n$st');
      if (thisLoadId != _currentLoadId) return;

      _consecutiveErrors++;
      if (_consecutiveErrors < 3) {
        debugPrint('[ApexAudioHandler] Attempting next track (consecutive failure count: $_consecutiveErrors)');
        await _skipToNext();
      } else {
        debugPrint('[ApexAudioHandler] Aborting auto-skip loop after 3 consecutive failures');
        await pause();
      }
    }
  }

  Future<void> _skipToNext() async {
    final queue = _queue.value;
    final index = _queueIndex.value;
    if (queue.isEmpty) return;

    if (_repeatMode.value == ApexRepeatMode.one) {
      await _player.seek(Duration.zero);
      await _player.play();
      _checkpointSession(position: Duration.zero);
      return;
    }

    if (index < queue.length - 1) {
      _queueIndex.add(index + 1);
      final nextSong = queue[index + 1];
      _updateMediaItem(nextSong);
      _checkpointSession(position: Duration.zero);
      await _loadAndPlay(nextSong);
    } else if (_repeatMode.value == ApexRepeatMode.all) {
      _queueIndex.add(0);
      final firstSong = queue[0];
      _updateMediaItem(firstSong);
      _checkpointSession(position: Duration.zero);
      await _loadAndPlay(firstSong);
    }
  }

  Future<void> _skipToPrevious() async {
    final queue = _queue.value;
    final index = _queueIndex.value;
    if (queue.isEmpty) return;

    if (_player.position.inSeconds > 3) {
      await _player.seek(Duration.zero);
      _checkpointSession(position: Duration.zero);
      return;
    }

    if (index > 0) {
      _queueIndex.add(index - 1);
      final prevSong = queue[index - 1];
      _updateMediaItem(prevSong);
      _checkpointSession(position: Duration.zero);
      await _loadAndPlay(prevSong);
    } else if (_repeatMode.value == ApexRepeatMode.all) {
      _queueIndex.add(queue.length - 1);
      final lastSong = queue.last;
      _updateMediaItem(lastSong);
      _checkpointSession(position: Duration.zero);
      await _loadAndPlay(lastSong);
    }
  }

  Future<void> _onTrackCompleted() async {
    final queue = _queue.value;
    final index = _queueIndex.value;
    if (queue.isEmpty) return;

    if (_repeatMode.value == ApexRepeatMode.one ||
        index < queue.length - 1 ||
        _repeatMode.value == ApexRepeatMode.all) {
      await _skipToNext();
      return;
    }

    // Last song in queue finished with repeat off: pause & rewind cleanly
    await _player.pause();
    await _player.seek(Duration.zero);
    _broadcastState();
    _checkpointSession(position: Duration.zero);
  }

  List<ApexSong> _shuffleQueue(List<ApexSong> songs, int fixedIndex) {
    final mutable = List<ApexSong>.from(songs);
    ApexSong? fixed;
    if (fixedIndex >= 0 && fixedIndex < mutable.length) {
      fixed = mutable.removeAt(fixedIndex);
    }
    mutable.shuffle();
    if (fixed != null) mutable.insert(0, fixed);
    return mutable;
  }

  void updateSongMetadata({
    required int songId,
    required String title,
    required String artist,
    required String album,
    String? genre,
    int? year,
    int? trackNumber,
  }) {
    bool queueUpdated = false;
    final updatedQueue = _queue.value.map((s) {
      if (s.id == songId) {
        queueUpdated = true;
        return s.copyWith(
          title: title,
          artist: artist,
          album: album,
          genre: genre ?? s.genre,
          year: year ?? s.year,
          trackNumber: trackNumber ?? s.trackNumber,
        );
      }
      return s;
    }).toList();

    if (_originalQueue.isNotEmpty) {
      _originalQueue = _originalQueue.map((s) {
        if (s.id == songId) {
          return s.copyWith(
            title: title,
            artist: artist,
            album: album,
            genre: genre ?? s.genre,
            year: year ?? s.year,
            trackNumber: trackNumber ?? s.trackNumber,
          );
        }
        return s;
      }).toList();
    }

    if (queueUpdated) {
      _queue.add(updatedQueue);
      final current = currentSong;
      if (current != null && current.id == songId) {
        _updateMediaItem(current);
        _checkpointSession();
      }
    }
  }

  void _updateMediaItem(ApexSong song) {
    final customArt = CustomArtworkStore.instance.getPath(songId: song.id);
    mediaItem.add(MediaItem(
      id: song.id.toString(),
      title: song.displayTitle,
      artist: song.displayArtist,
      album: song.displayAlbum,
      duration: song.duration,
      artUri: customArt != null
          ? Uri.file(customArt)
          : (song.albumId > 0
              ? Uri.parse(
                  'content://media/external/audio/albumart/${song.albumId}')
              : null),
    ));
  }

  void _broadcastState() {
    final playing = _player.playing;
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: switch (_player.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      },
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
    ));
  }

  @override
  Future<void> onTaskRemoved() async {
    debugPrint('[ApexAudioHandler] onTaskRemoved: isPlaying=${_player.playing}');
    _checkpointSession();
    // If not actively playing audio in foreground, stop service gracefully.
    // NEVER call _player.dispose() here; doing so would make any subsequent
    // playback fail upon reopening until system force-stop.
    if (!_player.playing) {
      await stop();
    }
  }

  Future<void> dispose() async {
    _checkpointTimer?.cancel();
    await _player.dispose();
    await _queue.close();
    await _queueIndex.close();
    await _repeatMode.close();
    await _shuffle.close();
  }
}
