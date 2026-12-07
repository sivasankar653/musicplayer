import '../../../data/models/song_model.dart';
import '../models/lyrics_model.dart';

/// Abstract interface for online lyrics services.
abstract class LyricsProvider {
  String get name;

  /// Fetches synchronized or plain lyrics for the given [song].
  /// Returns null if no matching lyrics could be found.
  Future<SongLyrics?> getLyrics(ApexSong song);

  /// Searches for lyrics matching a user query, returning candidate matches.
  Future<List<SongLyrics>> search(String query, {ApexSong? targetSong});
}
