import '../models/lyrics_model.dart';
import '../utils/telugu_lyrics_matcher.dart';

/// Comprehensive LRC parser supporting:
/// 1. Standard line-synced LRC: [mm:ss.xx] / [mm:ss.xxx]
/// 2. Multi-timestamp lines: [00:12.34][00:45.67] Line text
/// 3. Enhanced Karaoke word timestamps: [00:12.34] <00:12.34> Word <00:12.80> Word
/// 4. Parenthetical word timestamps: Word(00:12.34,00:12.80)
/// 5. Plain text fallback
class LrcParser {
  LrcParser._();

  static final RegExp _lineTimestampRegex =
      RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');

  static final RegExp _wordAngleTagRegex =
      RegExp(r'<(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?>');

  static final RegExp _wordParenTagRegex =
      RegExp(r'\((\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?,\s*(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\)');

  /// Shifts all LRC line (`[mm:ss.xx]`) and word (`<mm:ss.xx>`) timestamps by
  /// `-offsetMs` (since playback uses `position + timeOffset`), clamping at 0.
  static String bakeOffset(String rawLrc, int offsetMs) {
    if (offsetMs == 0 || rawLrc.trim().isEmpty) return rawLrc;

    String shiftMatch(Match m, String open, String close) {
      final mins = int.tryParse(m.group(1) ?? '0') ?? 0;
      final secs = int.tryParse(m.group(2) ?? '0') ?? 0;
      final fracStr = m.group(3) ?? '0';
      final msFrac = fracStr.length == 3
          ? (int.tryParse(fracStr) ?? 0)
          : (int.tryParse(fracStr.padRight(2, '0')) ?? 0) * 10;

      final oldMs = (mins * 60000) + (secs * 1000) + msFrac;
      final newMs = (oldMs - offsetMs).clamp(0, 35999999);
      final newMins = (newMs ~/ 60000).toString().padLeft(2, '0');
      final newSecs = ((newMs % 60000) ~/ 1000).toString().padLeft(2, '0');
      final newCentis = ((newMs % 1000) ~/ 10).toString().padLeft(2, '0');
      return '$open$newMins:$newSecs.$newCentis$close';
    }

    var shifted = rawLrc.replaceAllMapped(
      _lineTimestampRegex,
      (m) => shiftMatch(m, '[', ']'),
    );
    shifted = shifted.replaceAllMapped(
      _wordAngleTagRegex,
      (m) => shiftMatch(m, '<', '>'),
    );
    return shifted;
  }

  /// Parses raw LRC or plain text lyrics into structured [SongLyrics].
  static SongLyrics parse({
    required String rawContent,
    required String trackKey,
    required int songId,
    required String title,
    required String artist,
    required String album,
    required String provider,
    String? rawPlainLyrics,
  }) {
    if (rawContent.trim().isEmpty) {
      return SongLyrics.empty(
        trackKey: trackKey,
        songId: songId,
        title: title,
        artist: artist,
      );
    }

    final rawLines = rawContent.split(RegExp(r'\r?\n'));
    final List<_ParsedLineEntry> parsedEntries = [];
    bool hasWordTimings = false;

    for (final rawLine in rawLines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;

      // Ignore standard ID tags like [ar:Artist], [ti:Title], [al:Album], [length:03:45]
      if (RegExp(r'^\[(?:ar|ti|al|by|offset|length|re|ve):', caseSensitive: false)
          .hasMatch(trimmed)) {
        continue;
      }

      // Find all line timestamps
      final matches = _lineTimestampRegex.allMatches(trimmed).toList();
      if (matches.isEmpty) {
        // If line has no timestamp but is part of an ongoing stanza,
        // preserve it so lyrics are not truncated halfway through the song
        if (parsedEntries.isNotEmpty && !trimmed.startsWith('[')) {
          final last = parsedEntries.last;
          parsedEntries[parsedEntries.length - 1] = _ParsedLineEntry(
            timestamp: last.timestamp,
            text: '${last.text}\n$trimmed',
            words: last.words,
          );
        }
        continue;
      }

      // Extract line text by stripping timestamp brackets
      final lineContent = trimmed.replaceAll(_lineTimestampRegex, '').trim();
      final (cleanedLineText, words) = _parseWordTimings(lineContent);
      if (words.isNotEmpty) hasWordTimings = true;

      for (final match in matches) {
        final timestamp = _parseDuration(
          match.group(1)!,
          match.group(2)!,
          match.group(3),
        );

        parsedEntries.add(_ParsedLineEntry(
          timestamp: timestamp,
          text: cleanedLineText,
          words: words,
        ));
      }
    }

    // If no timestamped lines were parsed, fallback to plain text lines
    if (parsedEntries.isEmpty) {
      final plainText = rawPlainLyrics ?? rawContent;
      final plainLines = plainText
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .map((l) => LyricLine(text: l, timestamp: Duration.zero))
          .toList();

      return SongLyrics(
        trackKey: trackKey,
        songId: songId,
        title: title,
        artist: artist,
        album: album,
        plainLyrics: plainText,
        syncedLyrics: null,
        lines: plainLines,
        syncType: LyricsSyncType.none,
        provider: provider,
        fetchedAt: DateTime.now(),
        hasLyrics: plainLines.isNotEmpty,
        isTelugu: TeluguLyricsMatcher.containsTeluguScript(plainText),
      );
    }

    // Sort entries chronologically
    parsedEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // Construct final LyricLine list with computed end times
    final List<LyricLine> finalLines = [];
    for (int i = 0; i < parsedEntries.length; i++) {
      final entry = parsedEntries[i];
      Duration? endTime;

      if (entry.words.isNotEmpty) {
        endTime = entry.words.last.endTime;
      } else if (i < parsedEntries.length - 1) {
        endTime = parsedEntries[i + 1].timestamp;
      } else {
        endTime = entry.timestamp + const Duration(seconds: 4);
      }

      finalLines.add(LyricLine(
        text: entry.text,
        timestamp: entry.timestamp,
        endTime: endTime,
        words: entry.words,
      ));
    }

    final fullText = finalLines.map((l) => l.text).join('\n');
    final isTelugu = TeluguLyricsMatcher.containsTeluguScript(fullText);

    return SongLyrics(
      trackKey: trackKey,
      songId: songId,
      title: title,
      artist: artist,
      album: album,
      plainLyrics: rawPlainLyrics ?? fullText,
      syncedLyrics: rawContent,
      lines: finalLines,
      syncType: hasWordTimings ? LyricsSyncType.word : LyricsSyncType.line,
      provider: provider,
      fetchedAt: DateTime.now(),
      hasLyrics: finalLines.isNotEmpty,
      isTelugu: isTelugu,
    );
  }

  /// Parses enhanced karaoke word tags from line text.
  /// Format A: <00:12.34> Word <00:12.80> Word2
  /// Format B: Word(00:12.34,00:12.80) Word2(00:12.80,00:13.20)
  static (String, List<WordTiming>) _parseWordTimings(String lineContent) {
    // 1. Check Format A: Angle brackets <mm:ss.xx>
    if (_wordAngleTagRegex.hasMatch(lineContent)) {
      final matches = _wordAngleTagRegex.allMatches(lineContent).toList();
      final List<WordTiming> words = [];
      final StringBuffer cleanedBuffer = StringBuffer();

      for (int i = 0; i < matches.length; i++) {
        final currentMatch = matches[i];
        final startTime = _parseDuration(
          currentMatch.group(1)!,
          currentMatch.group(2)!,
          currentMatch.group(3),
        );

        final textStart = currentMatch.end;
        final textEnd =
            (i < matches.length - 1) ? matches[i + 1].start : lineContent.length;

        final wordText = lineContent.substring(textStart, textEnd).trim();
        if (wordText.isEmpty) continue;

        Duration endTime;
        if (i < matches.length - 1) {
          endTime = _parseDuration(
            matches[i + 1].group(1)!,
            matches[i + 1].group(2)!,
            matches[i + 1].group(3),
          );
        } else {
          endTime = startTime + const Duration(milliseconds: 600);
        }

        words.add(WordTiming(
          word: wordText,
          startTime: startTime,
          endTime: endTime,
        ));

        if (cleanedBuffer.isNotEmpty) cleanedBuffer.write(' ');
        cleanedBuffer.write(wordText);
      }

      if (words.isNotEmpty) {
        return (cleanedBuffer.toString(), words);
      }
    }

    // 2. Check Format B: Parentheses word(start,end)
    if (_wordParenTagRegex.hasMatch(lineContent)) {
      final matches = _wordParenTagRegex.allMatches(lineContent).toList();
      final List<WordTiming> words = [];
      final StringBuffer cleanedBuffer = StringBuffer();
      int lastEnd = 0;

      for (final m in matches) {
        final wordText = lineContent.substring(lastEnd, m.start).trim();
        final startTime = _parseDuration(m.group(1)!, m.group(2)!, m.group(3));
        final endTime = _parseDuration(m.group(4)!, m.group(5)!, m.group(6));

        if (wordText.isNotEmpty) {
          words.add(WordTiming(
            word: wordText,
            startTime: startTime,
            endTime: endTime,
          ));
          if (cleanedBuffer.isNotEmpty) cleanedBuffer.write(' ');
          cleanedBuffer.write(wordText);
        }
        lastEnd = m.end;
      }

      if (words.isNotEmpty) {
        return (cleanedBuffer.toString(), words);
      }
    }

    // Standard plain line text
    return (lineContent, const []);
  }

  static Duration _parseDuration(String minStr, String secStr, String? msStr) {
    final minutes = int.tryParse(minStr) ?? 0;
    final seconds = int.tryParse(secStr) ?? 0;
    int milliseconds = 0;

    if (msStr != null && msStr.isNotEmpty) {
      if (msStr.length == 2) {
        milliseconds = (int.tryParse(msStr) ?? 0) * 10;
      } else {
        milliseconds = int.tryParse(msStr) ?? 0;
      }
    }

    return Duration(
      minutes: minutes,
      seconds: seconds,
      milliseconds: milliseconds,
    );
  }
}

class _ParsedLineEntry {
  const _ParsedLineEntry({
    required this.timestamp,
    required this.text,
    required this.words,
  });

  final Duration timestamp;
  final String text;
  final List<WordTiming> words;
}
