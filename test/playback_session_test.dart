import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/audio/audio_handler.dart';
import 'package:musicplayer/data/models/song_model.dart';
import 'package:musicplayer/data/repositories/playback_session_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Playback Session Persistence Tests', () {
    late SharedPreferences prefs;
    late PlaybackSessionRepository repository;

    final testSong1 = ApexSong(
      id: 101,
      title: 'Starboy',
      artist: 'The Weeknd',
      album: 'Starboy',
      albumId: 10,
      artistId: 20,
      duration: const Duration(seconds: 230),
      path: '/storage/music/starboy.mp3',
      dateAdded: DateTime.fromMillisecondsSinceEpoch(1600000000000),
    );

    final testSong2 = ApexSong(
      id: 102,
      title: 'Blinding Lights',
      artist: 'The Weeknd',
      album: 'After Hours',
      albumId: 11,
      artistId: 20,
      duration: const Duration(seconds: 200),
      path: '/storage/music/blinding_lights.mp3',
      dateAdded: DateTime.fromMillisecondsSinceEpoch(1600000100000),
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      repository = PlaybackSessionRepository(prefs);
    });

    test('Saves and loads full playback session correctly', () async {
      await repository.saveSession(
        song: testSong1,
        position: const Duration(seconds: 45),
        queue: [testSong1, testSong2],
        queueIndex: 0,
        isShuffle: true,
        repeatMode: ApexRepeatMode.all,
        speed: 1.0,
      );

      final loaded = repository.loadSession();
      expect(loaded, isNotNull);
      expect(loaded!.songId, 101);
      expect(loaded.songPath, '/storage/music/starboy.mp3');
      expect(loaded.positionMs, 45000);
      expect(loaded.queueIds, [101, 102]);
      expect(loaded.queueIndex, 0);
      expect(loaded.isShuffle, true);
      expect(loaded.repeatMode, ApexRepeatMode.all);
      expect(loaded.speed, 1.0);
      expect(loaded.snapshotQueue.length, 2);
      expect(loaded.snapshotQueue[0].displayTitle, 'Starboy');
      expect(loaded.snapshotQueue[1].displayTitle, 'Blinding Lights');
    });

    test('Throttled position checkpoint saves position update', () async {
      await repository.saveSession(
        song: testSong1,
        position: const Duration(seconds: 10),
        queue: [testSong1],
        queueIndex: 0,
        isShuffle: false,
        repeatMode: ApexRepeatMode.off,
      );

      // Advance position by 5 seconds
      await repository.savePositionCheckpoint(const Duration(seconds: 15));

      final loaded = repository.loadSession();
      expect(loaded, isNotNull);
      expect(loaded!.positionMs, 15000);
      expect(loaded.songId, 101);
    });

    test('Discards minor sub-2-second position jitter during checkpoints', () async {
      await repository.saveSession(
        song: testSong1,
        position: const Duration(seconds: 10),
        queue: [testSong1],
        queueIndex: 0,
        isShuffle: false,
        repeatMode: ApexRepeatMode.off,
      );

      // Minor 500ms jitter should not trigger write
      await repository.savePositionCheckpoint(const Duration(milliseconds: 10500));

      final loaded = repository.loadSession();
      expect(loaded!.positionMs, 10000); // Retains 10000ms
    });

    test('Clears session cleanly', () async {
      await repository.saveSession(
        song: testSong1,
        position: const Duration(seconds: 10),
        queue: [testSong1],
        queueIndex: 0,
        isShuffle: false,
        repeatMode: ApexRepeatMode.off,
      );

      await repository.clearSession();
      expect(repository.loadSession(), isNull);
    });
  });

  group('Gesture & Swipe Velocity Calculations', () {
    test('Calculates swipe threshold correctly for next and previous track', () {
      bool isNextTrack(double velocity) => velocity < -300;
      bool isPrevTrack(double velocity) => velocity > 300;

      expect(isNextTrack(-450), true);
      expect(isNextTrack(-150), false);
      expect(isPrevTrack(450), true);
      expect(isPrevTrack(150), false);
    });
  });
}
