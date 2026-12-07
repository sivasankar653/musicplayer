import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../audio/audio_handler.dart';
import '../../data/database/apex_database.dart';
import '../../data/database/dao/favorites_dao.dart';
import '../../data/database/dao/history_dao.dart';
import '../../data/database/dao/playlist_dao.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/playback_session_repository.dart';

// ─── Infrastructure Providers ─────────────────────────────────────────────────

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be overridden in main');
});

final apexDatabaseProvider = Provider<ApexDatabase>((ref) {
  return ApexDatabase.instance;
});

final audioHandlerProvider = Provider<ApexAudioHandler>((ref) {
  throw UnimplementedError('AudioHandler must be overridden in main');
});

// ─── Repository Providers ─────────────────────────────────────────────────────

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return LibraryRepository();
});

final favoritesDaoProvider = Provider<FavoritesDao>((ref) {
  return FavoritesDao(ref.watch(apexDatabaseProvider));
});

final historyDaoProvider = Provider<HistoryDao>((ref) {
  return HistoryDao(ref.watch(apexDatabaseProvider));
});

final playlistDaoProvider = Provider<PlaylistDao>((ref) {
  return PlaylistDao(ref.watch(apexDatabaseProvider));
});

final playbackSessionRepositoryProvider =
    Provider<PlaybackSessionRepository>((ref) {
  return PlaybackSessionRepository(ref.watch(sharedPreferencesProvider));
});
