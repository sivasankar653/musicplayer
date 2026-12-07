import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/data/models/song_model.dart';

void main() {
  group('Library Alphabetical Indexing Tests', () {
    test('Sorts songs case-insensitively and computes accurate section offsets', () {
      final songs = [
        ApexSong(
          id: 1,
          title: 'Yesterday',
          artist: 'The Beatles',
          album: 'Help!',
          albumId: 10,
          artistId: 20,
          duration: const Duration(seconds: 125),
          path: '/storage/yesterday.mp3',
          dateAdded: DateTime.now(),
        ),
        ApexSong(
          id: 2,
          title: '99 Problems',
          artist: 'Jay-Z',
          album: 'The Black Album',
          albumId: 11,
          artistId: 21,
          duration: const Duration(seconds: 235),
          path: '/storage/99.mp3',
          dateAdded: DateTime.now(),
        ),
        ApexSong(
          id: 3,
          title: 'all along the watchtower',
          artist: 'Jimi Hendrix',
          album: 'Electric Ladyland',
          albumId: 12,
          artistId: 22,
          duration: const Duration(seconds: 240),
          path: '/storage/watchtower.mp3',
          dateAdded: DateTime.now(),
        ),
        ApexSong(
          id: 4,
          title: 'Bohemian Rhapsody',
          artist: 'Queen',
          album: 'A Night at the Opera',
          albumId: 13,
          artistId: 23,
          duration: const Duration(seconds: 354),
          path: '/storage/bohemian.mp3',
          dateAdded: DateTime.now(),
        ),
      ];

      // Sort alphabetically by title
      final sorted = List<ApexSong>.from(songs)
        ..sort((a, b) => a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()));

      expect(sorted[0].displayTitle, '99 Problems');
      expect(sorted[1].displayTitle, 'all along the watchtower');
      expect(sorted[2].displayTitle, 'Bohemian Rhapsody');
      expect(sorted[3].displayTitle, 'Yesterday');

      // Index mapping
      final indexMap = <String, int>{};
      for (int i = 0; i < sorted.length; i++) {
        final title = sorted[i].displayTitle.trim();
        final firstChar = title.isNotEmpty ? title[0].toUpperCase() : '#';
        final isLetter = RegExp(r'[A-Z]').hasMatch(firstChar);
        final key = isLetter ? firstChar : '#';
        if (!indexMap.containsKey(key)) {
          indexMap[key] = i;
        }
      }

      expect(indexMap['#'], 0);
      expect(indexMap['A'], 1);
      expect(indexMap['B'], 2);
      expect(indexMap['Y'], 3);
      expect(indexMap.containsKey('Z'), false);
    });

    test('Special characters and emojis map gracefully to # section', () {
      final song = ApexSong(
        id: 5,
        title: '✨ Sparkle',
        artist: 'Radwimps',
        album: 'Your Name',
        albumId: 14,
        artistId: 24,
        duration: const Duration(seconds: 180),
        path: '/storage/sparkle.mp3',
        dateAdded: DateTime.now(),
      );

      final title = song.displayTitle.trim();
      final firstChar = title.isNotEmpty ? title[0].toUpperCase() : '#';
      final isLetter = RegExp(r'[A-Z]').hasMatch(firstChar);
      final key = isLetter ? firstChar : '#';

      expect(key, '#');
    });
  });
}
