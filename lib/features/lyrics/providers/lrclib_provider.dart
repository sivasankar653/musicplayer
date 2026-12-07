import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../../data/models/song_model.dart';
import '../models/lyrics_model.dart';
import '../parsers/lrc_parser.dart';
import '../utils/telugu_lyrics_matcher.dart';
import 'lyrics_provider.dart';

/// LRCLIB Online Lyrics Provider.
/// Official docs: https://lrclib.net/docs
class LrclibProvider implements LyricsProvider {
  LrclibProvider({
    HttpClient? client,
    this.baseUrl = 'https://lrclib.net/api',
  }) : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 10));

  final HttpClient _client;
  final String baseUrl;

  static const String userAgent =
      'APEX Music Player/1.0.0 (https://github.com/sivasankar653/musicplayer)';

  DateTime? _rateLimitResetTime;

  @override
  String get name => 'lrclib';

  @override
  Future<SongLyrics?> getLyrics(ApexSong song) async {
    // If currently rate-limited, skip request gracefully
    if (_isRateLimited()) return null;

    final cleanedTitle = TeluguLyricsMatcher.cleanTitle(song.title);
    final cleanedArtist = TeluguLyricsMatcher.cleanArtist(song.artist);
    final cleanedAlbum = TeluguLyricsMatcher.cleanAlbum(song.album);
    final durationSeconds = song.duration.inSeconds;

    // 1. Try direct exact match via /api/get if title and artist exist
    if (cleanedTitle.isNotEmpty && cleanedArtist.isNotEmpty) {
      try {
        final queryParams = <String, String>{
          'track_name': cleanedTitle,
          'artist_name': cleanedArtist,
        };
        if (cleanedAlbum.isNotEmpty) {
          queryParams['album_name'] = cleanedAlbum;
        }
        if (durationSeconds > 0) {
          queryParams['duration'] = durationSeconds.toString();
        }

        final uri = Uri.parse('$baseUrl/get').replace(queryParameters: queryParams);
        final response = await _fetchJson(uri);

        if (response != null && _hasLyricsContent(response)) {
          final lyrics = _parseResponse(song, response);
          if (lyrics != null) return lyrics;
        }
      } catch (_) {
        // Fall through to staged search
      }
    }

    // 2. Staged search using Telugu-aware query generation
    final stagedQueries = TeluguLyricsMatcher.generateSearchQueries(song);
    for (final query in stagedQueries) {
      try {
        final uri = Uri.parse('$baseUrl/search').replace(queryParameters: {'q': query});
        final searchResults = await _fetchJsonArray(uri);

        if (searchResults.isNotEmpty) {
          // Find the best candidate that passes confidence threshold
          SongLyrics? bestMatch;
          double highestScore = 0.0;

          for (final item in searchResults) {
            if (!_hasLyricsContent(item)) continue;

            final candTitle = item['trackName'] ?? item['name'] ?? '';
            final candArtist = item['artistName'] ?? '';
            final candAlbum = item['albumName'] ?? '';
            final candDurationSeconds = (item['duration'] as num?)?.round() ?? 0;

            final score = TeluguLyricsMatcher.scoreCandidate(
              localTitle: song.title,
              localArtist: song.artist,
              localAlbum: song.album,
              localDuration: song.duration,
              candidateTitle: candTitle,
              candidateArtist: candArtist,
              candidateAlbum: candAlbum,
              candidateDuration: Duration(seconds: candDurationSeconds),
            );

            // Confidence threshold to accept valid candidate matches across varied title formats
            if (score > highestScore && score >= 0.38) {
              highestScore = score;
              bestMatch = _parseResponse(song, item);
            }
          }

          if (bestMatch != null) {
            return bestMatch;
          }
        }
      } catch (_) {
        continue;
      }
    }

    return null;
  }

  @override
  Future<List<SongLyrics>> search(String query, {ApexSong? targetSong}) async {
    if (_isRateLimited() || query.trim().isEmpty) return [];

    try {
      final uri = Uri.parse('$baseUrl/search').replace(queryParameters: {'q': query.trim()});
      final results = await _fetchJsonArray(uri);

      final List<SongLyrics> candidates = [];
      for (final item in results) {
        if (!_hasLyricsContent(item)) continue;

        final trackKey = targetSong != null
            ? '${targetSong.id}_${targetSong.title}'
            : (item['id']?.toString() ?? 'search_result');

        final cand = _parseResponse(
          targetSong ??
              ApexSong(
                id: 0,
                title: item['trackName'] ?? item['name'] ?? '',
                artist: item['artistName'] ?? '',
                album: item['albumName'] ?? '',
                albumId: 0,
                artistId: 0,
                duration: Duration(
                  seconds: (item['duration'] as num?)?.round() ?? 0,
                ),
                path: '',
                dateAdded: DateTime.now(),
              ),
          item,
          customTrackKey: trackKey,
        );

        if (cand != null) {
          candidates.add(cand);
        }
      }

      // Prefer complete synced lyrics & closer artist/title matches at the top
      candidates.sort((a, b) {
        final aSync = a.syncType != LyricsSyncType.none ? 1 : 0;
        final bSync = b.syncType != LyricsSyncType.none ? 1 : 0;
        if (aSync != bSync) return bSync.compareTo(aSync);

        if (targetSong != null) {
          final aScore = TeluguLyricsMatcher.scoreCandidate(
            localTitle: targetSong.title,
            localArtist: targetSong.artist,
            localAlbum: targetSong.album,
            localDuration: targetSong.duration,
            candidateTitle: a.title,
            candidateArtist: a.artist,
            candidateAlbum: a.album,
            candidateDuration: Duration.zero,
          );
          final bScore = TeluguLyricsMatcher.scoreCandidate(
            localTitle: targetSong.title,
            localArtist: targetSong.artist,
            localAlbum: targetSong.album,
            localDuration: targetSong.duration,
            candidateTitle: b.title,
            candidateArtist: b.artist,
            candidateAlbum: b.album,
            candidateDuration: Duration.zero,
          );
          if ((bScore - aScore).abs() > 0.12) {
            return bScore.compareTo(aScore);
          }
        }
        return b.lines.length.compareTo(a.lines.length);
      });

      return candidates;
    } catch (_) {
      return [];
    }
  }

  bool _isRateLimited() {
    if (_rateLimitResetTime == null) return false;
    if (DateTime.now().isAfter(_rateLimitResetTime!)) {
      _rateLimitResetTime = null;
      return false;
    }
    return true;
  }

  bool _hasLyricsContent(Map<String, dynamic> json) {
    final synced = json['syncedLyrics'] as String?;
    final plain = json['plainLyrics'] as String?;
    return (synced != null && synced.trim().isNotEmpty) ||
        (plain != null && plain.trim().isNotEmpty);
  }

  SongLyrics? _parseResponse(
    ApexSong song,
    Map<String, dynamic> json, {
    String? customTrackKey,
  }) {
    final syncedLyrics = json['syncedLyrics'] as String?;
    final plainLyrics = json['plainLyrics'] as String?;

    final rawToParse = (syncedLyrics != null && syncedLyrics.trim().isNotEmpty)
        ? syncedLyrics
        : (plainLyrics ?? '');

    if (rawToParse.trim().isEmpty) return null;

    final trackKey = customTrackKey ?? '${song.id}_${song.title}';
    final candTitle = json['trackName'] ?? json['name'] ?? song.title;
    final candArtist = json['artistName'] ?? song.artist;
    final candAlbum = json['albumName'] ?? song.album;

    return LrcParser.parse(
      rawContent: rawToParse,
      rawPlainLyrics: plainLyrics,
      trackKey: trackKey,
      songId: song.id,
      title: candTitle,
      artist: candArtist,
      album: candAlbum,
      provider: name,
    );
  }

  Future<Map<String, dynamic>?> _fetchJson(Uri uri) async {
    try {
      final request = await _client.getUrl(uri);
      request.headers.set('User-Agent', userAgent);
      request.headers.set('Accept', 'application/json');

      final response = await request.close().timeout(const Duration(seconds: 8));

      if (response.statusCode == 429) {
        _handleRateLimit(response);
        return null;
      }

      if (response.statusCode != 200) return null;

      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchJsonArray(Uri uri) async {
    try {
      final request = await _client.getUrl(uri);
      request.headers.set('User-Agent', userAgent);
      request.headers.set('Accept', 'application/json');

      final response = await request.close().timeout(const Duration(seconds: 8));

      if (response.statusCode == 429) {
        _handleRateLimit(response);
        return [];
      }

      if (response.statusCode != 200) return [];

      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  void _handleRateLimit(HttpClientResponse response) {
    final retryAfterHeader = response.headers.value('Retry-After');
    int waitSeconds = 30;
    if (retryAfterHeader != null) {
      waitSeconds = int.tryParse(retryAfterHeader) ?? 30;
    }
    _rateLimitResetTime = DateTime.now().add(Duration(seconds: waitSeconds));
  }
}
