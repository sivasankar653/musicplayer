import 'dart:convert';

/// Level of lyrics synchronization supported.
enum LyricsSyncType {
  /// Unsynchronized plain text
  none,

  /// Line-by-line LRC timestamps [mm:ss.xx]
  line,

  /// Word-by-word karaoke timestamps <mm:ss.xx>
  word,
}

/// A single word timing within a karaoke line.
class WordTiming {
  const WordTiming({
    required this.word,
    required this.startTime,
    required this.endTime,
  });

  final String word;
  final Duration startTime;
  final Duration endTime;

  Map<String, dynamic> toMap() => {
        'word': word,
        'start_ms': startTime.inMilliseconds,
        'end_ms': endTime.inMilliseconds,
      };

  factory WordTiming.fromMap(Map<String, dynamic> map) => WordTiming(
        word: map['word'] as String? ?? '',
        startTime: Duration(milliseconds: map['start_ms'] as int? ?? 0),
        endTime: Duration(milliseconds: map['end_ms'] as int? ?? 0),
      );
}

/// A line of lyrics with start timestamp and optional word timings.
class LyricLine {
  const LyricLine({
    required this.text,
    required this.timestamp,
    this.endTime,
    this.words = const [],
  });

  final String text;
  final Duration timestamp;
  final Duration? endTime;
  final List<WordTiming> words;

  bool get hasWordTimings => words.isNotEmpty;

  Map<String, dynamic> toMap() => {
        'text': text,
        'timestamp_ms': timestamp.inMilliseconds,
        'end_time_ms': endTime?.inMilliseconds,
        'words': words.map((w) => w.toMap()).toList(),
      };

  factory LyricLine.fromMap(Map<String, dynamic> map) => LyricLine(
        text: map['text'] as String? ?? '',
        timestamp: Duration(milliseconds: map['timestamp_ms'] as int? ?? 0),
        endTime: map['end_time_ms'] != null
            ? Duration(milliseconds: map['end_time_ms'] as int)
            : null,
        words: (map['words'] as List<dynamic>?)
                ?.map((w) => WordTiming.fromMap(w as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}

/// Full lyrics data for a song.
class SongLyrics {
  const SongLyrics({
    required this.trackKey,
    required this.songId,
    required this.title,
    required this.artist,
    required this.album,
    required this.plainLyrics,
    this.syncedLyrics,
    required this.lines,
    required this.syncType,
    required this.provider,
    required this.fetchedAt,
    this.hasLyrics = true,
    this.isTelugu = false,
    this.offsetMs = 0,
  });

  final String trackKey;
  final int songId;
  final String title;
  final String artist;
  final String album;
  final String plainLyrics;
  final String? syncedLyrics;
  final List<LyricLine> lines;
  final LyricsSyncType syncType;
  final String provider; // 'lrclib', 'lyrica', 'cache', 'manual'
  final DateTime fetchedAt;
  final bool hasLyrics;
  final bool isTelugu;
  final int offsetMs;

  SongLyrics copyWith({
    String? trackKey,
    int? songId,
    String? title,
    String? artist,
    String? album,
    String? plainLyrics,
    String? syncedLyrics,
    List<LyricLine>? lines,
    LyricsSyncType? syncType,
    String? provider,
    DateTime? fetchedAt,
    bool? hasLyrics,
    bool? isTelugu,
    int? offsetMs,
  }) {
    return SongLyrics(
      trackKey: trackKey ?? this.trackKey,
      songId: songId ?? this.songId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      plainLyrics: plainLyrics ?? this.plainLyrics,
      syncedLyrics: syncedLyrics ?? this.syncedLyrics,
      lines: lines ?? this.lines,
      syncType: syncType ?? this.syncType,
      provider: provider ?? this.provider,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      hasLyrics: hasLyrics ?? this.hasLyrics,
      isTelugu: isTelugu ?? this.isTelugu,
      offsetMs: offsetMs ?? this.offsetMs,
    );
  }

  /// Creates an empty placeholder for songs without lyrics.
  factory SongLyrics.empty({
    required String trackKey,
    required int songId,
    required String title,
    required String artist,
  }) =>
      SongLyrics(
        trackKey: trackKey,
        songId: songId,
        title: title,
        artist: artist,
        album: '',
        plainLyrics: '',
        lines: const [],
        syncType: LyricsSyncType.none,
        provider: 'none',
        fetchedAt: DateTime.now(),
        hasLyrics: false,
        offsetMs: 0,
      );

  /// Computes the index of the active line for a given playback position.
  int getActiveLineIndex(Duration position) {
    if (lines.isEmpty) return -1;
    if (position < lines.first.timestamp) return -1;

    for (int i = lines.length - 1; i >= 0; i--) {
      if (position >= lines[i].timestamp) {
        return i;
      }
    }
    return -1;
  }

  /// Computes the active word index within a line for karaoke mode.
  int getActiveWordIndex(int lineIndex, Duration position) {
    if (lineIndex < 0 || lineIndex >= lines.length) return -1;
    final line = lines[lineIndex];
    if (line.words.isEmpty) return -1;

    for (int i = 0; i < line.words.length; i++) {
      final w = line.words[i];
      if (position >= w.startTime && position <= w.endTime) {
        return i;
      }
    }

    // If past last word of line
    if (position > line.words.last.endTime) {
      return line.words.length - 1;
    }

    return 0;
  }

  Map<String, dynamic> toMap() => {
        'track_key': trackKey,
        'song_id': songId,
        'title': title,
        'artist': artist,
        'album': album,
        'plain_lyrics': plainLyrics,
        'synced_lyrics': syncedLyrics,
        'lines': jsonEncode(lines.map((l) => l.toMap()).toList()),
        'sync_type': syncType.name,
        'provider': provider,
        'fetched_at': fetchedAt.millisecondsSinceEpoch,
        'has_lyrics': hasLyrics ? 1 : 0,
        'is_telugu': isTelugu ? 1 : 0,
        'offset_ms': offsetMs,
      };

  factory SongLyrics.fromMap(Map<String, dynamic> map) {
    List<LyricLine> parsedLines = [];
    final linesRaw = map['lines'];
    if (linesRaw is String && linesRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(linesRaw) as List<dynamic>;
        parsedLines = decoded
            .map((item) => LyricLine.fromMap(item as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final syncTypeName = map['sync_type'] as String? ?? 'none';
    final syncType = LyricsSyncType.values.firstWhere(
      (e) => e.name == syncTypeName,
      orElse: () => LyricsSyncType.none,
    );

    return SongLyrics(
      trackKey: map['track_key'] as String? ?? '',
      songId: map['song_id'] as int? ?? 0,
      title: map['title'] as String? ?? '',
      artist: map['artist'] as String? ?? '',
      album: map['album'] as String? ?? '',
      plainLyrics: map['plain_lyrics'] as String? ?? '',
      syncedLyrics: map['synced_lyrics'] as String?,
      lines: parsedLines,
      syncType: syncType,
      provider: map['provider'] as String? ?? 'unknown',
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(
        map['fetched_at'] as int? ?? 0,
      ),
      hasLyrics: (map['has_lyrics'] as int? ?? 1) == 1,
      isTelugu: (map['is_telugu'] as int? ?? 0) == 1,
      offsetMs: map['offset_ms'] as int? ?? 0,
    );
  }
}
