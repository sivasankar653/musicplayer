import 'dart:math' as math;
import '../../../data/models/song_model.dart';

/// Utilities for Telugu song title cleaning, transliteration variants,
/// and metadata matching validation.
class TeluguLyricsMatcher {
  TeluguLyricsMatcher._();

  /// Regex pattern to detect Telugu script characters (Unicode U+0C00 - U+0C7F).
  static final RegExp _teluguRegex = RegExp(r'[\u0C00-\u0C7F]');

  /// Common film / video / marketing tags that pollute local song titles.
  static final List<RegExp> _filmAndMediaTagPatterns = [
    RegExp(r'\((?:from|movie|film|soundtrack|ost)[^)]*\)', caseSensitive: false),
    RegExp(r'\[(?:from|movie|film|soundtrack|ost)[^\]]*\]', caseSensitive: false),
    RegExp(r'-\s*(?:from|movie|film)[^-]*$', caseSensitive: false),
    RegExp(r'\((?:telugu|tamil|hindi|kannada|malayalam)\)', caseSensitive: false),
    RegExp(r'\[(?:telugu|tamil|hindi|kannada|malayalam)\]', caseSensitive: false),
    RegExp(r'-\s*(?:telugu|tamil|hindi|kannada|malayalam)', caseSensitive: false),
    RegExp(r'\((?:lyrical|lyric|lyrics|video|audio|full song|song|official|remix|cover|reprise|version)[^)]*\)',
        caseSensitive: false),
    RegExp(r'\[(?:lyrical|lyric|lyrics|video|audio|full song|song|official|remix|cover|reprise|version)[^\]]*\]',
        caseSensitive: false),
    RegExp(r'\b(?:lyrical video|full video song|official video|audio song|lyric video)\b',
        caseSensitive: false),
    RegExp(r'\b(?:128\s*kbps|320\s*kbps|flac|mp3|m4a|aac|hq|hd|cdrip|vbr)\b', caseSensitive: false),
    // Standalone film / movie / cinema tags
    RegExp(r'\b(?:movie|film|cinema)\b', caseSensitive: false),
    // Standalone video song / audio song / promotional markers
    RegExp(r'\b(?:full video song|lyrical video song|official video song|video song|audio song|lyrical video|lyric video|full video|lyrical|lyrics|lyric|promo|teaser|trailer)\b',
        caseSensitive: false),
    // Site watermarks in brackets: [Naasongs.fm], [iSongs.info], etc.
    RegExp(r'\[\s*(?:isongs|naasongs|sensongs|masstamilan|isaimini|atozmp3|southmp3|starmusiq|tamildada|pagalworld|hungama|wynk|jiosaavn|gaana)[^\]]*\]', caseSensitive: false),
    // Site watermarks in parentheses
    RegExp(r'\((?:isongs|naasongs|sensongs|masstamilan|isaimini|atozmp3|southmp3|starmusiq|tamildada|pagalworld)[^)]*\)', caseSensitive: false),
    // Domain stamps like SenSongsmp3.Co, naasongs.fm, isongs.info
    RegExp(r'\b(?:naasongs|sensongs|isongs|masstamilan|isaimini|atozmp3|southmp3|starmusiq|tamildada|pagalworld|sensongsmp3)\.[a-z0-9.]+\b', caseSensitive: false),
    // Separator website tags like - SenSongsmp3.Co or :: SenSongsmp3.Co
    RegExp(r'[-_:|]+\s*(?:naasongs|sensongs|isongs|masstamilan|isaimini|atozmp3|southmp3|starmusiq)[^\s]*', caseSensitive: false),
    // Standalone portal names
    RegExp(r'\b(?:sensongsmp3|naasongs|isongs|masstamilan|atozmp3)\b', caseSensitive: false),
    // Generic unknown tags
    RegExp(r'<\s*unknown\s*>', caseSensitive: false),
  ];

  /// Checks if a string contains native Telugu script.
  static bool containsTeluguScript(String text) {
    return _teluguRegex.hasMatch(text);
  }

  /// Cleans a song title by removing extraneous media tags, film prefixes,
  /// website stamps, track number prefixes, and trailing artists.
  static String cleanTitle(String rawTitle) {
    if (rawTitle.isEmpty) return '';

    String cleaned = rawTitle;

    // 1. Remove entire website tags in parentheses or brackets FIRST:
    // e.g. [iSongs.info], -(www.SenSongsMp3.co), [Naasongs.fm], [www.atozmp3.in]
    cleaned = cleaned.replaceAll(RegExp(r'[-_:|~]*\s*[\(\[][^()\[\]]*(?:www\.|sensongs|naasongs|isongs|atozmp3|masstamilan|isaimini|\.co|\.com|\.info|\.net|\.org)[^()\[\]]*[\)\]]', caseSensitive: false), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'[-_:|~]*\s*\(?\s*www\.[^\s)]+\)?', caseSensitive: false), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'[-_:|~]*\s*[\(\[]\s*[\)\]]', caseSensitive: false), ' ');

    // 2. Remove leading track numbers exposed at start: "01 - ", "04 - ", "05 - ", "01. ", "01 "
    cleaned = cleaned.replaceAll(RegExp(r'^\s*\d+[\s.-]+'), '').trim();

    // 3. Handle " :: " separator (e.g. "Ye Manishike Majiliyo :: SenSongsmp3.Co Arun Gopan...")
    if (cleaned.contains('::')) {
      final parts = cleaned.split('::');
      if (parts.isNotEmpty && parts.first.trim().length >= 2) {
        cleaned = parts.first.trim();
      }
    }

    // 4. Check for major YouTube / label section delimiters:
    // " _ ", " | ", " - ", " // ", " ~ "
    // e.g. "Okey Oka Lokam Lyrical _ Sashi Songs _ Aadi _ Sid Sriram _ Srinivas Naidu Nadikatla _ Arun Chiluveru"
    if (cleaned.contains(RegExp(r'\s+[_|/–~:]+\s+')) || cleaned.contains(' - ')) {
      final parts = cleaned
          .split(RegExp(r'\s+[_|/–~:]+\s+|\s+-\s+'))
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList();

      if (parts.isNotEmpty) {
        final firstPart = parts.first;
        // If the first part is pure digits (track number), take the second part
        if (RegExp(r'^\d+$').hasMatch(firstPart) && parts.length > 1) {
          cleaned = parts[1];
        } else {
          // If the first part has "Movie" or "Film", it is naming the film; the song is the second part
          final hadMoviePrefix = RegExp(r'\b(?:movie|film|cinema)\b', caseSensitive: false).hasMatch(firstPart);
          if (hadMoviePrefix && parts.length > 1) {
            cleaned = parts[1];
          } else {
            cleaned = firstPart;
          }
        }
      }
    }

    // 5. Convert snake_case underscores to spaces (e.g. Ye_Manishike_Majiliyo -> Ye Manishike Majiliyo)
    cleaned = cleaned.replaceAll('_', ' ');

    // 6. Apply regex removals for film and promotional tags
    for (final pattern in _filmAndMediaTagPatterns) {
      cleaned = cleaned.replaceAll(pattern, ' ');
    }

    // 7. Collapse spaces and trim
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    // 8. Remove any remaining leading track numbers if any were exposed
    cleaned = cleaned.replaceAll(RegExp(r'^\s*\d+[\s.-]+'), '');

    // 9. Collapse multiple spaces and trim punctuation
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    cleaned = cleaned.replaceAll(RegExp(r'^[-_:,\.\s]+|[-_:,\.\s]+$'), '');

    // 10. Final safety: remove any leftover standalone film/movie/promotional keywords or empty brackets
    cleaned = cleaned.replaceAll(RegExp(r'\b(?:movie|film|cinema|lyrical|lyrics|lyric|songs?|promo|teaser|trailer)\b', caseSensitive: false), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'[-_:|~]*\s*[\(\[]\s*[\)\]]', caseSensitive: false), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    cleaned = cleaned.replaceAll(RegExp(r'^[-_:,\.\s]+|[-_:,\.\s]+$'), '');

    return cleaned.isNotEmpty ? cleaned : rawTitle.trim();
  }

  /// Extracts the clean song title from a file path (without extension or track numbers).
  static String cleanFilename(String path) {
    if (path.isEmpty) return '';
    final filenameWithExt = path.split('/').last.split('\\').last;
    final dotIdx = filenameWithExt.lastIndexOf('.');
    final rawName = dotIdx > 0 ? filenameWithExt.substring(0, dotIdx) : filenameWithExt;
    return cleanTitle(rawName);
  }

  /// Extracts possible primary title candidates from composite or multi-part tags.
  static List<String> extractTitleSegments(String rawTitle) {
    final cleaned = cleanTitle(rawTitle);
    if (cleaned.isEmpty) return [];

    final Set<String> segments = {cleaned};

    // Also extract segments from rawTitle split by major delimiters: " _ ", " | ", " - ", " // "
    if (rawTitle.contains(RegExp(r'\s+[_|/–~:]+\s+')) || rawTitle.contains(' - ')) {
      final rawParts = rawTitle
          .split(RegExp(r'\s+[_|/–~:]+\s+|\s+-\s+'))
          .map((s) => cleanTitle(s))
          .where((s) => s.length >= 2);
      for (final p in rawParts) {
        segments.add(p);
      }
    }

    // Split on common delimiters used in composite music filenames / tags
    for (final delimiter in [' - ', ' | ', ' / ', ', ', ' // ']) {
      if (cleaned.contains(delimiter)) {
        final parts = cleaned.split(delimiter).map((s) => s.trim()).where((s) => s.length >= 2);
        for (final p in parts) {
          segments.add(p);
        }
      }
    }

    // Strip content within parentheses/brackets if present
    final withoutParens = cleaned.replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (withoutParens.isNotEmpty && withoutParens != cleaned) {
      segments.add(withoutParens);
    }

    return segments.toList();
  }

  /// Cleans artist metadata (e.g. strips " - Topic", "feat.", "ft.").
  static String cleanArtist(String rawArtist) {
    if (rawArtist.isEmpty ||
        rawArtist.toLowerCase() == 'unknown artist' ||
        rawArtist.toLowerCase() == '<unknown>') {
      return '';
    }

    String cleaned = rawArtist;
    cleaned = cleaned.replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\b(?:feat\.|ft\.|featuring)\b.*$', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    return cleaned;
  }

  /// Cleans album metadata (for Telugu songs, album is often movie name, e.g. "RRR", "Devara").
  static String cleanAlbum(String rawAlbum) {
    if (rawAlbum.isEmpty ||
        rawAlbum.toLowerCase() == 'unknown album' ||
        rawAlbum.toLowerCase() == '<unknown>') {
      return '';
    }

    String cleaned = rawAlbum;
    for (final pattern in _filmAndMediaTagPatterns) {
      cleaned = cleaned.replaceAll(pattern, ' ');
    }
    cleaned = cleaned.replaceAll(RegExp(r'\b(?:movie|film|cinema)\b', caseSensitive: false), ' ');
    return cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Generates staged search queries ordered by likelihood of matching on online providers.
  static List<String> generateSearchQueries(ApexSong song) {
    final segments = extractTitleSegments(song.title);
    final cleanedTitle = segments.isNotEmpty ? segments.first : cleanTitle(song.title);
    final cleanedFilename = cleanFilename(song.path);
    final cleanedArtist = cleanArtist(song.artist);
    final cleanedAlbum = cleanAlbum(song.album);

    final Set<String> queries = {};

    // 1. If tag title is invalid or corrupted (e.g. "[iSongs.info] 05 <unknown>"), prioritize cleaned filename
    final isTagSuspect = cleanedTitle.isEmpty ||
        cleanedTitle.toLowerCase() == 'unknown' ||
        cleanedTitle.toLowerCase() == '<unknown>' ||
        RegExp(r'^\d+$').hasMatch(cleanedTitle);

    final primaryTitle = (isTagSuspect && cleanedFilename.isNotEmpty)
        ? cleanedFilename
        : cleanedTitle;

    // 1. Pure Title alone (HIGHEST PRIORITY: avoids playback singer mismatch on LRCLIB!)
    if (primaryTitle.isNotEmpty && primaryTitle.length >= 2) {
      queries.add(primaryTitle);
    }

    // 2. Cleaned Filename alone (if different from primaryTitle)
    if (cleanedFilename.isNotEmpty && cleanedFilename != primaryTitle && cleanedFilename.length >= 2) {
      queries.add(cleanedFilename);
    }

    // 3. Primary Title + Movie (Album) name (Movie is far more reliable than singer in Indian music)
    if (primaryTitle.isNotEmpty && cleanedAlbum.isNotEmpty && cleanedAlbum.toLowerCase() != primaryTitle.toLowerCase()) {
      queries.add('$primaryTitle $cleanedAlbum');
    }

    // 4. Cleaned Filename + Movie (Album) name
    if (cleanedFilename.isNotEmpty && cleanedFilename != primaryTitle && cleanedAlbum.isNotEmpty) {
      queries.add('$cleanedFilename $cleanedAlbum');
    }

    // 5. Primary Title + Artist (Fallback if artist is known)
    if (primaryTitle.isNotEmpty && cleanedArtist.isNotEmpty && cleanedArtist.toLowerCase() != 'unknown') {
      queries.add('$primaryTitle $cleanedArtist');
    }

    // 6. Cleaned Filename + Artist
    if (cleanedFilename.isNotEmpty && cleanedFilename != primaryTitle && cleanedArtist.isNotEmpty) {
      queries.add('$cleanedFilename $cleanedArtist');
    }

    // 7. Title segments & standalone candidate words
    for (final seg in [primaryTitle, cleanedFilename, ...segments]) {
      if (seg.isNotEmpty && seg.length >= 2) {
        queries.add(seg);
        if (cleanedAlbum.isNotEmpty && cleanedAlbum.toLowerCase() != seg.toLowerCase()) {
          queries.add('$seg $cleanedAlbum');
        }
        if (cleanedArtist.isNotEmpty) {
          queries.add('$seg $cleanedArtist');
        }
      }
    }

    // 7. Romanized transliteration variant
    final variantTitle = _generateTransliterationVariant(primaryTitle);
    if (variantTitle != primaryTitle && variantTitle.isNotEmpty) {
      if (cleanedArtist.isNotEmpty) {
        queries.add('$variantTitle $cleanedArtist');
      }
      if (cleanedAlbum.isNotEmpty) {
        queries.add('$variantTitle $cleanedAlbum');
      }
      queries.add(variantTitle);
    }

    // 8. Fallback: Only add raw title if it doesn't contain noise words like Movie/Unknown/Watermarks
    final rawTrimmed = song.title.trim();
    final isDirty = RegExp(r'\b(?:movie|film|cinema|unknown|www\.|sensongs|naasongs|isongs)\b', caseSensitive: false).hasMatch(rawTrimmed) ||
        rawTrimmed.contains('<') ||
        rawTrimmed.contains('::') ||
        rawTrimmed.contains('http');
    if (!isDirty && rawTrimmed.isNotEmpty && rawTrimmed != primaryTitle) {
      queries.add(rawTrimmed);
    }

    return queries.toList();
  }

  /// Generates common vowel & consonant transliteration variations
  /// (e.g. "aa" <-> "a", "ee" <-> "i", "oo" <-> "u", "th" <-> "t").
  static String _generateTransliterationVariant(String title) {
    if (containsTeluguScript(title)) return title;

    String lower = title.toLowerCase();
    String variant = lower;

    // Normalizing doubled vowels to single, or vice versa
    variant = variant.replaceAll('aa', 'a');
    variant = variant.replaceAll('ee', 'i');
    variant = variant.replaceAll('oo', 'u');
    variant = variant.replaceAll('th', 't');
    variant = variant.replaceAll('chh', 'ch');

    return variant != lower ? variant : '';
  }

  /// Validates candidate result from an online provider against local song metadata.
  /// Returns a confidence score between 0.0 and 1.0.
  static double scoreCandidate({
    required String localTitle,
    required String localArtist,
    required String localAlbum,
    required Duration localDuration,
    required String candidateTitle,
    required String candidateArtist,
    required String candidateAlbum,
    required Duration candidateDuration,
  }) {
    final cleanedLocalTitle = cleanTitle(localTitle).toLowerCase();
    final segments = extractTitleSegments(localTitle).map((s) => s.toLowerCase());
    final cleanedCandTitle = cleanTitle(candidateTitle).toLowerCase();
    final cCandArtist = cleanArtist(candidateArtist).toLowerCase();
    final cLocalArtist = cleanArtist(localArtist).toLowerCase();
    final cLocalAlbum = cleanAlbum(localAlbum).toLowerCase();
    final cCandAlbum = cleanAlbum(candidateAlbum).toLowerCase();

    // 1. Title Similarity (Weight: 55%)
    double titleSim = _calculateStringSimilarity(cleanedLocalTitle, cleanedCandTitle);
    for (final seg in segments) {
      final sim = _calculateStringSimilarity(seg, cleanedCandTitle);
      if (sim > titleSim) {
        titleSim = sim;
      }
    }

    // 2. Artist or Album Match (Weight: 25%)
    double metadataScore = 0.0;
    // Check if candidate artist appears anywhere in local title (common when title has artists!)
    if (cCandArtist.isNotEmpty) {
      // Split candidate artist by comma or &
      final candArtistTokens = cCandArtist.split(RegExp(r'[,&]')).map((s) => s.trim()).where((s) => s.length > 2);
      bool anyArtistInLocalTitle = false;
      for (final a in candArtistTokens) {
        if (cleanedLocalTitle.contains(a)) {
          anyArtistInLocalTitle = true;
          break;
        }
      }

      if (anyArtistInLocalTitle) {
        metadataScore = 1.0;
        // If local title contains candidate artist AND candidate title, boost title score as well
        titleSim = math.max(titleSim, 0.95);
      } else if (cLocalArtist.isNotEmpty) {
        if (cCandArtist.contains(cLocalArtist) || cLocalArtist.contains(cCandArtist)) {
          metadataScore = 1.0;
        } else {
          metadataScore = _calculateStringSimilarity(cLocalArtist, cCandArtist);
        }
      }
    }

    if (metadataScore < 0.5 && cLocalAlbum.isNotEmpty && (cCandAlbum.isNotEmpty || cleanedCandTitle.contains(cLocalAlbum))) {
      // Telugu song film album match
      if (cCandAlbum.contains(cLocalAlbum) || cLocalAlbum.contains(cCandAlbum)) {
        metadataScore = 0.9;
      }
    }

    // 3. Duration Match (Weight: 20%)
    double durationScore = 0.0;
    if (localDuration.inSeconds > 0 && candidateDuration.inSeconds > 0) {
      final diff = (localDuration.inSeconds - candidateDuration.inSeconds).abs();
      if (diff <= 3) {
        durationScore = 1.0;
      } else if (diff <= 8) {
        durationScore = 0.85;
      } else if (diff <= 15) {
        durationScore = 0.6;
      } else if (diff <= 25) {
        durationScore = 0.3;
      }
    } else {
      // If duration unknown, treat as neutral
      durationScore = 0.6;
    }

    final totalScore = (titleSim * 0.55) + (metadataScore * 0.25) + (durationScore * 0.20);
    return totalScore.clamp(0.0, 1.0);
  }

  /// Computes token-based and Levenshtein-based similarity between two strings.
  static double _calculateStringSimilarity(String s1, String s2) {
    if (s1 == s2) return 1.0;
    if (s1.isEmpty || s2.isEmpty) return 0.0;

    // Substring containment check
    if (s1.contains(s2) || s2.contains(s1)) {
      final ratio = math.min(s1.length, s2.length) / math.max(s1.length, s2.length);
      return math.max(0.75, ratio);
    }

    // Token set intersection (Jaccard similarity on words)
    final words1 = s1.split(RegExp(r'\s+')).where((w) => w.length > 1).toSet();
    final words2 = s2.split(RegExp(r'\s+')).where((w) => w.length > 1).toSet();

    if (words1.isNotEmpty && words2.isNotEmpty) {
      final intersection = words1.intersection(words2).length;
      final union = words1.union(words2).length;
      final jaccard = intersection / union;
      if (jaccard > 0.5) return jaccard;
    }

    // Levenshtein distance on normalized strings
    final dist = _levenshtein(s1, s2);
    final maxLen = math.max(s1.length, s2.length);
    return (1.0 - (dist / maxLen)).clamp(0.0, 1.0);
  }

  static int _levenshtein(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    List<int> v0 = List<int>.filled(t.length + 1, 0);
    List<int> v1 = List<int>.filled(t.length + 1, 0);

    for (int i = 0; i <= t.length; i++) {
      v0[i] = i;
    }

    for (int i = 0; i < s.length; i++) {
      v1[0] = i + 1;
      for (int j = 0; j < t.length; j++) {
        final cost = (s[i] == t[j]) ? 0 : 1;
        v1[j + 1] = math.min(
          v1[j] + 1,
          math.min(v0[j + 1] + 1, v0[j] + cost),
        );
      }
      for (int j = 0; j <= t.length; j++) {
        v0[j] = v1[j];
      }
    }
    return v1[t.length];
  }
}
