import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/data/models/song_model.dart';

void main() {
  group('ApexSong model', () {
    test('display properties fallback correctly', () {
      final songWithFallback = ApexSong(
        id: 1,
        title: '',
        artist: '',
        album: '',
        albumId: 10,
        artistId: 20,
        duration: const Duration(seconds: 180),
        path: '/storage/emulated/0/Music/MyTrack.mp3',
        dateAdded: DateTime.now(),
      );

      expect(songWithFallback.displayTitle, 'MyTrack');
      expect(songWithFallback.displayArtist, 'Unknown Artist');
      expect(songWithFallback.displayAlbum, 'Unknown Album');
    });

    test('display properties use explicit values when present', () {
      final song = ApexSong(
        id: 2,
        title: 'Starboy',
        artist: 'The Weeknd',
        album: 'Starboy',
        albumId: 11,
        artistId: 21,
        duration: const Duration(seconds: 230),
        path: '/storage/emulated/0/Music/starboy.mp3',
        dateAdded: DateTime.now(),
      );

      expect(song.displayTitle, 'Starboy');
      expect(song.displayArtist, 'The Weeknd');
      expect(song.displayAlbum, 'Starboy');
    });

    test('copyWith works as expected', () {
      final song = ApexSong(
        id: 3,
        title: 'Blinding Lights',
        artist: 'The Weeknd',
        album: 'After Hours',
        albumId: 12,
        artistId: 21,
        duration: const Duration(seconds: 200),
        path: '/storage/emulated/0/Music/blinding_lights.mp3',
        dateAdded: DateTime.now(),
        isFavorite: false,
      );

      final updated = song.copyWith(isFavorite: true, playCount: 5);
      expect(updated.isFavorite, true);
      expect(updated.playCount, 5);
      expect(updated.title, 'Blinding Lights');
    });
  });
}
