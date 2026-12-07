import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/data/models/song_model.dart';
import 'package:musicplayer/features/lyrics/models/lyrics_model.dart';
import 'package:musicplayer/features/lyrics/parsers/lrc_parser.dart';
import 'package:musicplayer/features/lyrics/utils/telugu_lyrics_matcher.dart';

void main() {
  group('TeluguLyricsMatcher Tests', () {
    test('Cleans movie, media, and marketing noise from Telugu titles', () {
      expect(
        TeluguLyricsMatcher.cleanTitle('Naatu Naatu (From "RRR") [Telugu]'),
        equals('Naatu Naatu'),
      );
      expect(
        TeluguLyricsMatcher.cleanTitle('Chuttamalle (Lyrical Video) - Devara'),
        equals('Chuttamalle'),
      );
      expect(
        TeluguLyricsMatcher.cleanTitle('Kurchi Madathapetti - Guntur Kaaram [Full Video Song]'),
        equals('Kurchi Madathapetti'),
      );
      expect(
        TeluguLyricsMatcher.cleanTitle('Samajavaragamana (Telugu) 320Kbps'),
        equals('Samajavaragamana'),
      );
      expect(
        TeluguLyricsMatcher.cleanTitle('Ye Manishike Majiliyo :: SenSongsmp3.Co Arun Gopan, Chinmayi Sripaada, Baby Anusha'),
        equals('Ye Manishike Majiliyo'),
      );
      expect(
        TeluguLyricsMatcher.cleanTitle('Ratthaalu-[Naasongs.fm] [Naasongs.fm]'),
        equals('Ratthaalu'),
      );
    });

    test('Correctly extracts real song names for corrupt files in music_guessing.csv', () {
      // 1. "01 - Ay Pilla.mp3" with tag "[iSongs.info] 01 Haricharan"
      final song1 = ApexSong(
        id: 1,
        title: '[iSongs.info] 01 Haricharan',
        artist: 'Haricharan',
        album: 'Love Story',
        albumId: 1,
        artistId: 1,
        duration: const Duration(minutes: 4),
        path: '/storage/emulated/0/Music/01 - Ay Pilla.mp3',
        dateAdded: DateTime.now(),
      );
      final q1 = TeluguLyricsMatcher.generateSearchQueries(song1);
      expect(q1.any((q) => q.toLowerCase().contains('ay pilla')), isTrue,
          reason: 'Should extract "Ay Pilla" from filename when tag is watermarked');

      // 2. "Manmadha Movie - Manmadha Full Video Song - Simbu ,Jyothika.m4a" with tag "Manmadha Movie <unknown>"
      expect(
        TeluguLyricsMatcher.cleanTitle('Manmadha Movie <unknown>'),
        equals('Manmadha'),
      );
      expect(
        TeluguLyricsMatcher.cleanTitle('01 - Manmadha-(www.SenSongsMp3.co)'),
        equals('Manmadha'),
      );
      expect(
        TeluguLyricsMatcher.cleanTitle('Okey Oka Lokam Lyrical _ Sashi Songs _ Aadi _ Sid Sriram _ Srinivas Naidu Nadikatla _ Arun Chiluveru'),
        equals('Okey Oka Lokam'),
      );
      expect(
        TeluguLyricsMatcher.cleanFilename('Manmadha Movie - Manmadha Full Video Song - Simbu ,Jyothika.m4a'),
        equals('Manmadha'),
      );

      final song2 = ApexSong(
        id: 2,
        title: 'Manmadha Movie <unknown>',
        artist: 'Yuvan Shankar Raja',
        album: 'Manmadha',
        albumId: 2,
        artistId: 2,
        duration: const Duration(minutes: 4),
        path: '/storage/emulated/0/Music/Manmadha Movie - Manmadha Full Video Song - Simbu ,Jyothika.m4a',
        dateAdded: DateTime.now(),
      );
      final q2 = TeluguLyricsMatcher.generateSearchQueries(song2);
      expect(q2.any((q) => q.toLowerCase().contains('manmadha')), isTrue);
      expect(q2.any((q) => q.toLowerCase().contains('movie')), isFalse,
          reason: 'Search query must never contain "Movie"');

      // 3. "[iSongs.info] 05 - Oka Thotalo.mp3" with tag "[iSongs.info] 05 <unknown>"
      final song3 = ApexSong(
        id: 3,
        title: '[iSongs.info] 05 <unknown>',
        artist: 'Unknown',
        album: 'Unknown',
        albumId: 3,
        artistId: 3,
        duration: const Duration(minutes: 3),
        path: '/storage/emulated/0/Music/[iSongs.info] 05 - Oka Thotalo.mp3',
        dateAdded: DateTime.now(),
      );
      final q3 = TeluguLyricsMatcher.generateSearchQueries(song3);
      expect(q3.any((q) => q.toLowerCase().contains('oka thotalo')), isTrue,
          reason: 'Should extract "Oka Thotalo" from filename');
    });

    test('Accurately detects Telugu script (Unicode U+0C00 - U+0C7F)', () {
      expect(TeluguLyricsMatcher.containsTeluguScript('నాటు నాటు'), isTrue);
      expect(TeluguLyricsMatcher.containsTeluguScript('చుట్టమల్లే'), isTrue);
      expect(TeluguLyricsMatcher.containsTeluguScript('Naatu Naatu'), isFalse);
      expect(TeluguLyricsMatcher.containsTeluguScript('Telugu Song (తెలుగు)'), isTrue);
    });

    test('Generates staged Telugu search queries prioritizing title + movie album', () {
      final song = ApexSong(
        id: 101,
        title: 'Chuttamalle (From "Devara") [Telugu]',
        artist: 'Anirudh Ravichander',
        album: 'Devara Part 1',
        albumId: 5,
        artistId: 10,
        duration: const Duration(minutes: 3, seconds: 45),
        path: '/storage/music/chuttamalle.mp3',
        dateAdded: DateTime.now(),
      );

      final queries = TeluguLyricsMatcher.generateSearchQueries(song);
      expect(queries, isNotEmpty);
      expect(queries.any((q) => q.contains('Chuttamalle Anirudh Ravichander')), isTrue);
      expect(queries.any((q) => q.contains('Chuttamalle Devara Part 1')), isTrue);
      expect(queries.contains('Chuttamalle'), isTrue);
    });

    test('Scores candidate matches accurately and rejects weak matches', () {
      final highScore = TeluguLyricsMatcher.scoreCandidate(
        localTitle: 'Naatu Naatu',
        localArtist: 'Rahul Sipligunj',
        localAlbum: 'RRR',
        localDuration: const Duration(seconds: 215),
        candidateTitle: 'Naatu Naatu (From "RRR")',
        candidateArtist: 'Rahul Sipligunj, Kaala Bhairava',
        candidateAlbum: 'RRR',
        candidateDuration: const Duration(seconds: 216), // within 1 second
      );
      expect(highScore, greaterThan(0.80));

      final weakScore = TeluguLyricsMatcher.scoreCandidate(
        localTitle: 'Chuttamalle',
        localArtist: 'Anirudh',
        localAlbum: 'Devara',
        localDuration: const Duration(seconds: 220),
        candidateTitle: 'Fear Song',
        candidateArtist: 'Anirudh',
        candidateAlbum: 'Devara',
        candidateDuration: const Duration(seconds: 200),
      );
      expect(weakScore, lessThan(0.55));
    });
  });

  group('LrcParser Tests', () {
    test('Parses standard line-synced LRC accurately', () {
      const lrc = '''
[ti:Naatu Naatu]
[ar:Rahul Sipligunj]
[00:15.50]Polam gattu dummulona pottharaju thaalamesinattu
[00:20.10]Gundu gutthi gundelona pullikoodu thittinattu
[00:25.80]Pachhi mirapa koosamesi mirapakaaya kosinattu
''';

      final lyrics = LrcParser.parse(
        rawContent: lrc,
        trackKey: 'song_1',
        songId: 1,
        title: 'Naatu Naatu',
        artist: 'Rahul Sipligunj',
        album: 'RRR',
        provider: 'lrclib',
      );

      expect(lyrics.hasLyrics, isTrue);
      expect(lyrics.syncType, equals(LyricsSyncType.line));
      expect(lyrics.lines.length, equals(3));
      expect(lyrics.lines[0].text, equals('Polam gattu dummulona pottharaju thaalamesinattu'));
      expect(lyrics.lines[0].timestamp, equals(const Duration(seconds: 15, milliseconds: 500)));
      expect(lyrics.lines[1].timestamp, equals(const Duration(seconds: 20, milliseconds: 100)));
    });

    test('Parses genuine word-by-word karaoke enhanced LRC', () {
      const enhancedLrc = '''
[00:10.00] <00:10.00> Naatu <00:10.50> Naatu <00:11.00> Naatu <00:11.50> Veera <00:12.00> Naatu
[00:14.00] <00:14.00> Gundello <00:14.80> Dhadalu <00:15.50> Repela
''';

      final lyrics = LrcParser.parse(
        rawContent: enhancedLrc,
        trackKey: 'song_karaoke',
        songId: 2,
        title: 'Naatu Naatu',
        artist: 'Rahul Sipligunj',
        album: 'RRR',
        provider: 'lrclib',
      );

      expect(lyrics.hasLyrics, isTrue);
      expect(lyrics.syncType, equals(LyricsSyncType.word));
      expect(lyrics.lines.length, equals(2));

      final line1 = lyrics.lines[0];
      expect(line1.hasWordTimings, isTrue);
      expect(line1.words.length, equals(5));
      expect(line1.words[0].word, equals('Naatu'));
      expect(line1.words[0].startTime, equals(const Duration(seconds: 10)));
      expect(line1.words[0].endTime, equals(const Duration(seconds: 10, milliseconds: 500)));
      expect(line1.words[1].word, equals('Naatu'));
      expect(line1.words[1].startTime, equals(const Duration(seconds: 10, milliseconds: 500)));
    });

    test('Falls back gracefully to plain lyrics when no timestamps exist', () {
      const plain = '''
Polam gattu dummulona pottharaju thaalamesinattu
Gundu gutthi gundelona pullikoodu thittinattu
''';

      final lyrics = LrcParser.parse(
        rawContent: plain,
        trackKey: 'plain_1',
        songId: 3,
        title: 'Naatu Naatu',
        artist: 'Rahul Sipligunj',
        album: 'RRR',
        provider: 'plain',
      );

      expect(lyrics.hasLyrics, isTrue);
      expect(lyrics.syncType, equals(LyricsSyncType.none));
      expect(lyrics.lines.length, equals(2));
      expect(lyrics.lines[0].timestamp, equals(Duration.zero));
    });

    test('Parses multi-timestamp lines correctly', () {
      const multiTagLrc = '''
[00:10.00][00:40.00] Repetitive Chorus Line
''';

      final lyrics = LrcParser.parse(
        rawContent: multiTagLrc,
        trackKey: 'multi_1',
        songId: 4,
        title: 'Sample',
        artist: 'Sample',
        album: 'Sample',
        provider: 'test',
      );

      expect(lyrics.lines.length, equals(2));
      expect(lyrics.lines[0].timestamp, equals(const Duration(seconds: 10)));
      expect(lyrics.lines[1].timestamp, equals(const Duration(seconds: 40)));
      expect(lyrics.lines[0].text, equals('Repetitive Chorus Line'));
      expect(lyrics.lines[1].text, equals('Repetitive Chorus Line'));
    });
  });

  group('SongLyrics Playback Synchronization Tests', () {
    test('Accurately determines active line index for playback position', () {
      final lines = [
        const LyricLine(
          text: 'Line 1',
          timestamp: Duration(seconds: 10),
          endTime: Duration(seconds: 15),
        ),
        const LyricLine(
          text: 'Line 2',
          timestamp: Duration(seconds: 15),
          endTime: Duration(seconds: 22),
        ),
        const LyricLine(
          text: 'Line 3',
          timestamp: Duration(seconds: 22),
          endTime: Duration(seconds: 30),
        ),
      ];

      final lyrics = SongLyrics(
        trackKey: 'sync_test',
        songId: 10,
        title: 'Test',
        artist: 'Test',
        album: 'Test',
        plainLyrics: 'Line 1\nLine 2\nLine 3',
        lines: lines,
        syncType: LyricsSyncType.line,
        provider: 'test',
        fetchedAt: DateTime.now(),
      );

      // Before first line
      expect(lyrics.getActiveLineIndex(const Duration(seconds: 5)), equals(-1));
      // At line 1
      expect(lyrics.getActiveLineIndex(const Duration(seconds: 10)), equals(0));
      expect(lyrics.getActiveLineIndex(const Duration(seconds: 12)), equals(0));
      // At line 2
      expect(lyrics.getActiveLineIndex(const Duration(seconds: 15)), equals(1));
      expect(lyrics.getActiveLineIndex(const Duration(seconds: 20)), equals(1));
      // At line 3
      expect(lyrics.getActiveLineIndex(const Duration(seconds: 25)), equals(2));
    });

    test('Accurately determines active word index within line for karaoke', () {
      final words = [
        const WordTiming(
          word: 'Naatu',
          startTime: Duration(seconds: 10),
          endTime: Duration(seconds: 10, milliseconds: 600),
        ),
        const WordTiming(
          word: 'Naatu',
          startTime: Duration(seconds: 10, milliseconds: 600),
          endTime: Duration(seconds: 11, milliseconds: 200),
        ),
        const WordTiming(
          word: 'Veera',
          startTime: Duration(seconds: 11, milliseconds: 200),
          endTime: Duration(seconds: 12),
        ),
      ];

      final line = LyricLine(
        text: 'Naatu Naatu Veera',
        timestamp: const Duration(seconds: 10),
        words: words,
      );

      final lyrics = SongLyrics(
        trackKey: 'k_test',
        songId: 11,
        title: 'Karaoke Test',
        artist: 'Artist',
        album: 'Album',
        plainLyrics: 'Naatu Naatu Veera',
        lines: [line],
        syncType: LyricsSyncType.word,
        provider: 'test',
        fetchedAt: DateTime.now(),
      );

      // At word 0
      expect(lyrics.getActiveWordIndex(0, const Duration(seconds: 10, milliseconds: 200)), equals(0));
      // At word 1
      expect(lyrics.getActiveWordIndex(0, const Duration(seconds: 10, milliseconds: 800)), equals(1));
      // At word 2
      expect(lyrics.getActiveWordIndex(0, const Duration(seconds: 11, milliseconds: 500)), equals(2));
    });

    test('LrcParser.bakeOffset shifts line and word timestamps accurately', () {
      const raw = '[00:20.00] First line\n[00:05.00] <00:05.50> Early word';
      // Negative offset (-8000ms) delays lyrics by 8s -> timestamps increase by 8s
      final delayed = LrcParser.bakeOffset(raw, -8000);
      expect(delayed, contains('[00:28.00] First line'));
      expect(delayed, contains('[00:13.00] <00:13.50> Early word'));

      // Positive offset (+8000ms) advances lyrics by 8s -> timestamps decrease by 8s, clamped at 00:00.00
      final advanced = LrcParser.bakeOffset(raw, 8000);
      expect(advanced, contains('[00:12.00] First line'));
      expect(advanced, contains('[00:00.00] <00:00.00> Early word'));
    });
  });
}
