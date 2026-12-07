import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../data/models/song_model.dart';
import '../../data/database/apex_database.dart';
import '../../data/database/models/playlist_db_model.dart';
import '../../shared/providers/infrastructure_providers.dart';

// ─── Permission state ─────────────────────────────────────────────────────────

final permissionGrantedProvider = StateProvider<bool?>((ref) => null);

// ─── All songs ────────────────────────────────────────────────────────────────

final allSongsProvider = FutureProvider<List<ApexSong>>((ref) {
  final repo = ref.watch(libraryRepositoryProvider);
  return repo.getAllSongs();
});

// ─── Albums ───────────────────────────────────────────────────────────────────

final allAlbumsProvider = FutureProvider<List<ApexAlbum>>((ref) {
  final repo = ref.watch(libraryRepositoryProvider);
  return repo.getAllAlbums();
});

// ─── Artists ──────────────────────────────────────────────────────────────────

final allArtistsProvider = FutureProvider<List<ApexArtist>>((ref) {
  final repo = ref.watch(libraryRepositoryProvider);
  return repo.getAllArtists();
});

// ─── Genres ───────────────────────────────────────────────────────────────────

final allGenresProvider = FutureProvider<List<ApexGenre>>((ref) {
  final repo = ref.watch(libraryRepositoryProvider);
  return repo.getAllGenres();
});

// ─── Album songs ──────────────────────────────────────────────────────────────

final albumSongsProvider =
    FutureProvider.family<List<ApexSong>, int>((ref, albumId) {
  final repo = ref.watch(libraryRepositoryProvider);
  return repo.getSongsForAlbum(albumId);
});

// ─── Artist songs ─────────────────────────────────────────────────────────────

final artistSongsProvider =
    FutureProvider.family<List<ApexSong>, int>((ref, artistId) {
  final repo = ref.watch(libraryRepositoryProvider);
  return repo.getSongsForArtist(artistId);
});

// ─── Search ───────────────────────────────────────────────────────────────────

final searchQueryProvider = StateProvider<String>((ref) => '');

final searchResultsProvider = FutureProvider<List<ApexSong>>((ref) async {
  final query = ref.watch(searchQueryProvider);
  if (query.trim().isEmpty) return [];
  final allSongs = await ref.watch(allSongsProvider.future);
  final q = query.toLowerCase();
  return allSongs.where((s) {
    return s.displayTitle.toLowerCase().contains(q) ||
        s.displayArtist.toLowerCase().contains(q) ||
        s.displayAlbum.toLowerCase().contains(q);
  }).toList();
});

// ─── Playlists ────────────────────────────────────────────────────────────────

final allPlaylistsProvider =
    FutureProvider<List<PlaylistDbModel>>((ref) {
  return ref.watch(playlistDaoProvider).getAllPlaylists();
});

final playlistSongsProvider =
    FutureProvider.family<List<ApexSong>, int>((ref, playlistId) async {
  final dao = ref.watch(playlistDaoProvider);
  final repo = ref.watch(libraryRepositoryProvider);
  final songIds = await dao.getSongIdsForPlaylist(playlistId);
  if (songIds.isEmpty) return [];
  final allSongs = await repo.getAllSongs();
  final songMap = {for (final s in allSongs) s.id: s};
  return songIds.map((id) => songMap[id]).whereType<ApexSong>().toList();
});

// ─── Excluded Folders ──────────────────────────────────────────────────────────

class ExcludedFoldersNotifier extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() async {
    return ApexDatabase.instance.getExcludedFolders();
  }

  Future<void> excludeFolder(String path, {String? folderName}) async {
    await ApexDatabase.instance.addExcludedFolder(path, folderName: folderName);
    ref.read(libraryRepositoryProvider).clearCache();
    ref.invalidate(allSongsProvider);
    ref.invalidate(allAlbumsProvider);
    ref.invalidate(allArtistsProvider);
    ref.invalidate(allGenresProvider);
    state = AsyncData(await ApexDatabase.instance.getExcludedFolders());
  }

  Future<void> unexcludeFolder(String path) async {
    await ApexDatabase.instance.removeExcludedFolder(path);
    ref.read(libraryRepositoryProvider).clearCache();
    ref.invalidate(allSongsProvider);
    ref.invalidate(allAlbumsProvider);
    ref.invalidate(allArtistsProvider);
    ref.invalidate(allGenresProvider);
    state = AsyncData(await ApexDatabase.instance.getExcludedFolders());
  }

  Future<void> clearAll() async {
    await ApexDatabase.instance.clearExcludedFolders();
    ref.read(libraryRepositoryProvider).clearCache();
    ref.invalidate(allSongsProvider);
    ref.invalidate(allAlbumsProvider);
    ref.invalidate(allArtistsProvider);
    ref.invalidate(allGenresProvider);
    state = AsyncData(await ApexDatabase.instance.getExcludedFolders());
  }
}

final excludedFoldersProvider =
    AsyncNotifierProvider<ExcludedFoldersNotifier, List<String>>(
        ExcludedFoldersNotifier.new);

final discoveredFoldersProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(excludedFoldersProvider);
  return ref.watch(libraryRepositoryProvider).getDiscoveredFolders();
});

// ─── Library Sorting ──────────────────────────────────────────────────────────

enum LibrarySortBy {
  recentlyAdded,
  mostPlayed,
  title,
  artist,
}

final librarySortByProvider =
    StateProvider<LibrarySortBy>((ref) => LibrarySortBy.title);
final librarySortAscendingProvider = StateProvider<bool>((ref) => true);


