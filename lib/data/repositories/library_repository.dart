import 'dart:async';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';
import '../database/apex_database.dart';
import '../models/song_model.dart';

class LibraryRepository {
  final OnAudioQuery _audioQuery = OnAudioQuery();
  Future<void> _lastQuery = Future.value();
  List<ApexSong>? _cachedSongs;

  Future<bool> hasPermission() async {
    try {
      final audioStatus = await Permission.audio.status;
      if (audioStatus.isGranted) return true;
      final storageStatus = await Permission.storage.status;
      if (storageStatus.isGranted) return true;
      return false;
    } catch (_) {
      return true;
    }
  }

  /// Serializes queries to prevent concurrent calls to OnAudioQuery which crashes
  /// the underlying Android plugin with "IllegalStateException: Reply already submitted".
  Future<T> _synchronized<T>(Future<T> Function() action) async {
    final prev = _lastQuery;
    final completer = Completer<void>();
    _lastQuery = completer.future;
    try {
      await prev;
      return await action();
    } finally {
      completer.complete();
    }
  }

  void clearCache() {
    _cachedSongs = null;
  }

  // ─── Songs ─────────────────────────────────────────────────────────────────

  Future<List<ApexSong>> getAllSongs({bool forceRefresh = false}) async {
    if (forceRefresh) {
      _cachedSongs = null;
    }
    if (!forceRefresh && _cachedSongs != null) {
      return _cachedSongs!;
    }
    final permitted = await hasPermission();
    if (!permitted) {
      return _cachedSongs ?? [];
    }
    return _synchronized(() async {
      if (!forceRefresh && _cachedSongs != null) {
        return _cachedSongs!;
      }
      try {
        final results = await _audioQuery.querySongs(
          sortType: SongSortType.DISPLAY_NAME,
          orderType: OrderType.ASC_OR_SMALLER,
          uriType: UriType.EXTERNAL,
          ignoreCase: true,
        );
        final overrides = await ApexDatabase.instance.getAllSongOverrides();
        final excludedFolders = await ApexDatabase.instance.getExcludedFolders();

        final mapped = <ApexSong>[];
        for (final s in results) {
          final rawPath = (s.data.isNotEmpty ? s.data : s.uri) ?? '';
          if (_isSongExcluded(rawPath, excludedFolders)) {
            continue;
          }
          var mappedSong = _mapSong(s);
          if (overrides.containsKey(mappedSong.id)) {
            final o = overrides[mappedSong.id]!;
            final oTitle = (o['title'] as String?) ?? '';
            final oArtist = (o['artist'] as String?) ?? '';
            final oAlbum = (o['album'] as String?) ?? '';
            final oGenre = o['genre'] as String?;
            final oYear = o['year'] as int?;
            final oTrack = o['track_number'] as int?;

            mappedSong = mappedSong.copyWith(
              title: oTitle.isNotEmpty ? oTitle : mappedSong.title,
              artist: oArtist.isNotEmpty ? oArtist : mappedSong.artist,
              album: oAlbum.isNotEmpty ? oAlbum : mappedSong.album,
              genre: oGenre != null && oGenre.isNotEmpty ? oGenre : mappedSong.genre,
              year: oYear ?? mappedSong.year,
              trackNumber: oTrack ?? mappedSong.trackNumber,
            );
          }
          mapped.add(mappedSong);
        }
        _cachedSongs = mapped;
        return mapped;
      } catch (_) {
        return _cachedSongs ?? [];
      }
    });
  }

  bool _isSongExcluded(String path, List<String> excludedDirs) {
    if (path.isEmpty || excludedDirs.isEmpty) return false;
    final normPath = path.replaceAll('\\', '/').toLowerCase();
    final noSpacePath = normPath.replaceAll(' ', '');

    for (final dir in excludedDirs) {
      if (dir.trim().isEmpty) continue;
      final normDir = dir.replaceAll('\\', '/').toLowerCase().trim();
      final cleanDir = normDir.endsWith('/')
          ? normDir.substring(0, normDir.length - 1)
          : normDir;
      final noSpaceDir = cleanDir.replaceAll(' ', '');

      // 1. Direct path or prefix match (with exact spacing)
      if (normPath == cleanDir || normPath.startsWith('$cleanDir/')) {
        return true;
      }

      // 2. Space-insensitive path or prefix match (e.g. "WhatsApp old" vs "WhatsAppold")
      if (noSpacePath == noSpaceDir || noSpacePath.startsWith('$noSpaceDir/')) {
        return true;
      }

      // 3. Folder name or partial path match
      if (!cleanDir.contains('/')) {
        final segments = normPath.split('/');
        final dirSegments = normPath.contains('.') && segments.length > 1
            ? segments.sublist(0, segments.length - 1)
            : segments;
        if (dirSegments.contains(cleanDir) ||
            dirSegments.any((s) => s.replaceAll(' ', '') == noSpaceDir)) {
          return true;
        }
      } else {
        if (normPath.contains('/$cleanDir/') ||
            normPath.endsWith('/$cleanDir') ||
            noSpacePath.contains('/$noSpaceDir/') ||
            noSpacePath.endsWith('/$noSpaceDir')) {
          return true;
        }
      }
    }
    return false;
  }

  /// Discovers all audio folders on device along with their exclusion state.
  Future<List<Map<String, dynamic>>> getDiscoveredFolders() async {
    return _synchronized(() async {
      try {
        final results = await _audioQuery.querySongs(
          sortType: SongSortType.DISPLAY_NAME,
          orderType: OrderType.ASC_OR_SMALLER,
          uriType: UriType.EXTERNAL,
          ignoreCase: true,
        );
        final excludedFolders = await ApexDatabase.instance.getExcludedFolders();
        final folderMap = <String, Map<String, dynamic>>{};

        for (final s in results) {
          final rawPath = (s.data.isNotEmpty ? s.data : s.uri) ?? '';
          if (rawPath.isEmpty) continue;
          final norm = rawPath.replaceAll('\\', '/');
          final dirPath = norm.contains('/')
              ? norm.substring(0, norm.lastIndexOf('/'))
              : norm;
          final folderName = dirPath.contains('/')
              ? dirPath.split('/').last
              : dirPath;

          if (!folderMap.containsKey(dirPath)) {
            final isExcluded = _isSongExcluded(dirPath, excludedFolders);
            folderMap[dirPath] = {
              'path': dirPath,
              'name': folderName.isNotEmpty ? folderName : 'Root',
              'count': 1,
              'isExcluded': isExcluded,
            };
          } else {
            folderMap[dirPath]!['count'] =
                (folderMap[dirPath]!['count'] as int) + 1;
          }
        }

        for (final ex in excludedFolders) {
          if (!folderMap.containsKey(ex)) {
            folderMap[ex] = {
              'path': ex,
              'name': ex.split('/').last,
              'count': 0,
              'isExcluded': true,
            };
          } else {
            folderMap[ex]!['isExcluded'] = true;
          }
        }

        final list = folderMap.values.toList();
        list.sort((a, b) => (a['name'] as String)
            .toLowerCase()
            .compareTo((b['name'] as String).toLowerCase()));
        return list;
      } catch (_) {
        return [];
      }
    });
  }

  Future<void> updateSongMetadata({
    required int songId,
    required String title,
    required String artist,
    required String album,
    String? genre,
    int? year,
    int? trackNumber,
  }) async {
    await ApexDatabase.instance.saveSongOverride(
      songId: songId,
      title: title,
      artist: artist,
      album: album,
      genre: genre,
      year: year,
      trackNumber: trackNumber,
    );
    if (_cachedSongs != null) {
      _cachedSongs = _cachedSongs!.map((s) {
        if (s.id == songId) {
          return s.copyWith(
            title: title,
            artist: artist,
            album: album,
            genre: genre ?? s.genre,
            year: year ?? s.year,
            trackNumber: trackNumber ?? s.trackNumber,
          );
        }
        return s;
      }).toList();
    }
  }

  Future<List<ApexSong>> getSongsForAlbum(int albumId) async {
    return _synchronized(() async {
      try {
        final excludedFolders = await ApexDatabase.instance.getExcludedFolders();
        final results = await _audioQuery.queryAudiosFrom(
          AudiosFromType.ALBUM_ID,
          albumId,
          sortType: SongSortType.DISPLAY_NAME,
        );
        return results
            .where((s) => !_isSongExcluded((s.data.isNotEmpty ? s.data : s.uri) ?? '', excludedFolders))
            .map(_mapSong)
            .toList();
      } catch (_) {
        return [];
      }
    });
  }

  Future<List<ApexSong>> getSongsForArtist(int artistId) async {
    return _synchronized(() async {
      try {
        final excludedFolders = await ApexDatabase.instance.getExcludedFolders();
        final results = await _audioQuery.queryAudiosFrom(
          AudiosFromType.ARTIST_ID,
          artistId,
          sortType: SongSortType.DISPLAY_NAME,
        );
        return results
            .where((s) => !_isSongExcluded((s.data.isNotEmpty ? s.data : s.uri) ?? '', excludedFolders))
            .map(_mapSong)
            .toList();
      } catch (_) {
        return [];
      }
    });
  }

  Future<List<ApexSong>> getSongsForGenre(int genreId) async {
    return _synchronized(() async {
      try {
        final excludedFolders = await ApexDatabase.instance.getExcludedFolders();
        final results = await _audioQuery.queryAudiosFrom(
          AudiosFromType.GENRE_ID,
          genreId,
        );
        return results
            .where((s) => !_isSongExcluded((s.data.isNotEmpty ? s.data : s.uri) ?? '', excludedFolders))
            .map(_mapSong)
            .toList();
      } catch (_) {
        return [];
      }
    });
  }

  // ─── Albums ────────────────────────────────────────────────────────────────

  Future<List<ApexAlbum>> getAllAlbums() async {
    return _synchronized(() async {
      try {
        final songs = await getAllSongs();
        final songsByAlbumId = <int, List<ApexSong>>{};
        for (final s in songs) {
          if (s.albumId > 0) {
            songsByAlbumId.putIfAbsent(s.albumId, () => []).add(s);
          }
        }
        final results = await _audioQuery.queryAlbums(
          sortType: AlbumSortType.ALBUM,
          orderType: OrderType.ASC_OR_SMALLER,
        );
        final mapped = results
            .where((a) => songsByAlbumId.containsKey(a.id))
            .map((a) {
              final albumSongs = songsByAlbumId[a.id]!;
              final base = _mapAlbum(a);
              final firstAlbumName = albumSongs.first.displayAlbum;
              final firstArtistName = albumSongs.first.displayArtist;
              return ApexAlbum(
                id: base.id,
                name: firstAlbumName,
                artist: firstArtistName.isNotEmpty ? firstArtistName : base.artist,
                songCount: albumSongs.length,
              );
            })
            .toList();
        mapped.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return mapped;
      } catch (_) {
        return [];
      }
    });
  }

  // ─── Artists ───────────────────────────────────────────────────────────────

  Future<List<ApexArtist>> getAllArtists() async {
    return _synchronized(() async {
      try {
        final songs = await getAllSongs();
        final validArtistIds = songs.map((s) => s.artistId).where((id) => id > 0).toSet();
        final results = await _audioQuery.queryArtists(
          sortType: ArtistSortType.ARTIST,
          orderType: OrderType.ASC_OR_SMALLER,
        );
        return results
            .where((a) => validArtistIds.contains(a.id))
            .map(_mapArtist)
            .toList();
      } catch (_) {
        return [];
      }
    });
  }

  // ─── Genres ────────────────────────────────────────────────────────────────

  Future<List<ApexGenre>> getAllGenres() async {
    return _synchronized(() async {
      try {
        final songs = await getAllSongs();
        final validGenreNames = songs
            .map((s) => s.genre?.trim().toLowerCase())
            .where((g) => g != null && g.isNotEmpty)
            .toSet();
        final results = await _audioQuery.queryGenres(
          sortType: GenreSortType.GENRE,
          orderType: OrderType.ASC_OR_SMALLER,
        );
        return results
            .where((g) => validGenreNames.contains(g.genre.trim().toLowerCase()))
            .map(_mapGenre)
            .toList();
      } catch (_) {
        return [];
      }
    });
  }

  // ─── Search ────────────────────────────────────────────────────────────────

  Future<List<ApexSong>> search(String query) async {
    if (query.trim().isEmpty) return [];
    return _synchronized(() async {
      try {
        final results = await _audioQuery.queryWithFilters(
          query,
          WithFiltersType.AUDIOS,
        );
        return results.map((r) => _mapSong(r as SongModel)).toList();
      } catch (_) {
        return [];
      }
    });
  }

  // ─── Mappers ───────────────────────────────────────────────────────────────

  ApexSong _mapSong(SongModel s) {
    final rawPath = (s.data.isNotEmpty ? s.data : s.uri) ?? '';
    return ApexSong(
      id: s.id,
      title: s.title,
      artist: s.artist ?? '',
      album: s.album ?? '',
      albumId: s.albumId ?? 0,
      artistId: s.artistId ?? 0,
      duration: Duration(milliseconds: s.duration ?? 0),
      path: rawPath,
      dateAdded: DateTime.fromMillisecondsSinceEpoch(
          (s.dateAdded ?? 0) * 1000),
      trackNumber: s.track,
      genre: s.genre,
      size: s.size,
    );
  }

  ApexAlbum _mapAlbum(AlbumModel a) => ApexAlbum(
        id: a.id,
        name: a.album,
        artist: a.artist ?? '',
        songCount: a.numOfSongs,
        firstYear: null,
      );

  ApexArtist _mapArtist(ArtistModel a) => ApexArtist(
        id: a.id,
        name: a.artist,
        songCount: a.numberOfTracks ?? 0,
        albumCount: a.numberOfAlbums ?? 0,
      );

  ApexGenre _mapGenre(GenreModel g) => ApexGenre(
        id: g.id,
        name: g.genre,
        songCount: g.numOfSongs,
      );
}
