import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../../data/models/song_model.dart';
import '../models/lyrics_model.dart';
import '../parsers/lrc_parser.dart';
import '../utils/telugu_lyrics_matcher.dart';
import 'lyrics_provider.dart';

/// Secondary Lyrics Provider adapter (supports Lyrica API or optional self-hosted instance).
/// Official Lyrica docs: https://wilooper.github.io/lyrica-api/developers.html
class SecondaryLyricsProvider implements LyricsProvider {
  SecondaryLyricsProvider({
    HttpClient? client,
    this.baseUrl = 'https://api.lyrica.ovh',
    this.enabled = true,
  }) : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 8));

  final HttpClient _client;
  final String baseUrl;
  final bool enabled;

  @override
  String get name => 'secondary_lyrica';

  @override
  Future<SongLyrics?> getLyrics(ApexSong song) async {
    if (!enabled) return null;

    final title = TeluguLyricsMatcher.cleanTitle(song.title);
    final artist = TeluguLyricsMatcher.cleanArtist(song.artist);
    if (title.isEmpty) return null;

    try {
      final uri = Uri.parse('$baseUrl/v1/lyrics').replace(queryParameters: {
        'title': title,
        if (artist.isNotEmpty) 'artist': artist,
      });

      final request = await _client.getUrl(uri);
      request.headers.set('User-Agent', 'APEX Music Player/1.0.0');
      request.headers.set('Accept', 'application/json');

      final response = await request.close().timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;

      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;

      final rawLrc = decoded['lyrics'] as String? ?? decoded['lrc'] as String?;
      if (rawLrc == null || rawLrc.trim().isEmpty) return null;

      return LrcParser.parse(
        rawContent: rawLrc,
        trackKey: '${song.id}_${song.title}',
        songId: song.id,
        title: decoded['title'] as String? ?? song.title,
        artist: decoded['artist'] as String? ?? song.artist,
        album: song.album,
        provider: name,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<SongLyrics>> search(String query, {ApexSong? targetSong}) async {
    if (!enabled || query.trim().isEmpty) return [];
    return [];
  }
}
