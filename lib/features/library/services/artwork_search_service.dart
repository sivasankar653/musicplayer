import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

class OnlineArtworkResult {
  const OnlineArtworkResult({
    required this.thumbnailUrl,
    required this.highResUrl,
    required this.title,
    required this.artist,
    required this.album,
    required this.source,
    this.genre,
    this.year,
    this.trackNumber,
  });

  final String thumbnailUrl;
  final String highResUrl;
  final String title;
  final String artist;
  final String album;
  final String source;
  final String? genre;
  final int? year;
  final int? trackNumber;
}

/// Searches online album cover art via iTunes Search API and Deezer API
/// using the song title or album name.
class ArtworkSearchService {
  ArtworkSearchService({HttpClient? client})
      : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 10));

  final HttpClient _client;

  Future<List<OnlineArtworkResult>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final results = <OnlineArtworkResult>[];
    final seenUrls = <String>{};

    final futures = await Future.wait([
      _searchItunes(trimmed),
      _searchDeezer(trimmed),
    ]);

    for (final list in futures) {
      for (final item in list) {
        if (seenUrls.add(item.highResUrl)) {
          results.add(item);
        }
      }
    }

    return results;
  }

  Future<List<OnlineArtworkResult>> _searchItunes(String query) async {
    try {
      final uri = Uri.https('itunes.apple.com', '/search', {
        'term': query,
        'media': 'music',
        'entity': 'song',
        'limit': '16',
      });
      final req = await _client.getUrl(uri);
      req.headers.set('User-Agent', 'APEX Music Player/1.0');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const [];

      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final items = (decoded['results'] as List<dynamic>?) ?? const [];

      final out = <OnlineArtworkResult>[];
      for (final raw in items) {
        if (raw is! Map<String, dynamic>) continue;
        final art100 = (raw['artworkUrl100'] as String?) ?? '';
        if (art100.isEmpty) continue;
        final highRes = art100.replaceAll('100x100bb', '600x600bb');
        final releaseDate = (raw['releaseDate'] as String?) ?? '';
        final year = releaseDate.length >= 4
            ? int.tryParse(releaseDate.substring(0, 4))
            : null;
        out.add(OnlineArtworkResult(
          thumbnailUrl: art100.replaceAll('100x100bb', '200x200bb'),
          highResUrl: highRes,
          title: (raw['trackName'] as String?) ?? '',
          artist: (raw['artistName'] as String?) ?? '',
          album: (raw['collectionName'] as String?) ?? '',
          source: 'iTunes',
          genre: raw['primaryGenreName'] as String?,
          year: year,
          trackNumber: (raw['trackNumber'] as num?)?.toInt(),
        ));
      }
      return out;
    } catch (e) {
      debugPrint('[ArtworkSearchService] iTunes search error: $e');
      return const [];
    }
  }

  Future<List<OnlineArtworkResult>> _searchDeezer(String query) async {
    try {
      final uri = Uri.https('api.deezer.com', '/search', {
        'q': query,
        'limit': '12',
      });
      final req = await _client.getUrl(uri);
      req.headers.set('User-Agent', 'APEX Music Player/1.0');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const [];

      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final items = (decoded['data'] as List<dynamic>?) ?? const [];

      final out = <OnlineArtworkResult>[];
      for (final raw in items) {
        if (raw is! Map<String, dynamic>) continue;
        final albumMap = raw['album'] as Map<String, dynamic>?;
        final artistMap = raw['artist'] as Map<String, dynamic>?;
        final thumb = (albumMap?['cover_medium'] as String?) ?? '';
        final highRes = (albumMap?['cover_xl'] as String?) ??
            (albumMap?['cover_big'] as String?) ??
            thumb;
        if (highRes.isEmpty) continue;

        out.add(OnlineArtworkResult(
          thumbnailUrl: thumb.isNotEmpty ? thumb : highRes,
          highResUrl: highRes,
          title: (raw['title'] as String?) ?? '',
          artist: (artistMap?['name'] as String?) ?? '',
          album: (albumMap?['title'] as String?) ?? '',
          source: 'Deezer',
        ));
      }
      return out;
    } catch (e) {
      debugPrint('[ArtworkSearchService] Deezer search error: $e');
      return const [];
    }
  }

  Future<Uint8List?> downloadImageBytes(String url) async {
    try {
      final uri = Uri.parse(url);
      final req = await _client.getUrl(uri);
      req.headers.set('User-Agent', 'APEX Music Player/1.0');
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;

      final chunks = <int>[];
      await for (final chunk in res) {
        chunks.addAll(chunk);
      }
      if (chunks.isEmpty) return null;
      return Uint8List.fromList(chunks);
    } catch (e) {
      debugPrint('[ArtworkSearchService] Download failed: $e');
      return null;
    }
  }
}

