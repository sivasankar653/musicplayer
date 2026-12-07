import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../database/apex_database.dart';

/// Incremented whenever custom artwork is saved or removed so widgets & palettes rebuild.
final customArtworkVersionProvider = StateProvider<int>((ref) => 0);

/// Fast synchronous in-memory store of custom album artwork file paths,
/// backed by SQLite `song_overrides.artwork_path`.
class CustomArtworkStore {
  CustomArtworkStore._();
  static final CustomArtworkStore instance = CustomArtworkStore._();

  final Map<int, String> _songArtworkPaths = {};
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final rows = await ApexDatabase.instance.getAllCustomArtworks();
      for (final row in rows) {
        final songId = row['song_id'] as int;
        final artPath = row['artwork_path'] as String?;
        if (artPath != null && artPath.isNotEmpty && File(artPath).existsSync()) {
          _songArtworkPaths[songId] = artPath;
        }
      }
    } catch (e) {
      debugPrint('[CustomArtworkStore] Failed loading custom artworks: $e');
    }
  }

  /// Synchronously returns custom artwork file path strictly for [songId] if present.
  String? getPath({int? songId, int? albumId}) {
    if (songId != null && songId > 0) {
      return _songArtworkPaths[songId];
    }
    return null;
  }

  Future<String> saveArtworkBytes({
    required int songId,
    int? albumId,
    required Uint8List bytes,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final artDir = Directory(p.join(dir.path, 'custom_artwork'));
    if (!artDir.existsSync()) {
      await artDir.create(recursive: true);
    }

    // Use a timestamped filename to bust Flutter's FileImage cache immediately
    final oldPath = _songArtworkPaths[songId];
    final fileName = 'art_${songId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final file = File(p.join(artDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);

    if (oldPath != null && oldPath != file.path) {
      try {
        final oldFile = File(oldPath);
        if (oldFile.existsSync()) await oldFile.delete();
      } catch (_) {}
    }

    _songArtworkPaths[songId] = file.path;

    await ApexDatabase.instance.saveCustomArtwork(
      songId: songId,
      albumId: albumId,
      artworkPath: file.path,
    );

    return file.path;
  }

  Future<void> clearArtwork({required int songId, int? albumId}) async {
    final oldPath = _songArtworkPaths.remove(songId);
    if (oldPath != null) {
      try {
        final oldFile = File(oldPath);
        if (oldFile.existsSync()) await oldFile.delete();
      } catch (_) {}
    }
    await ApexDatabase.instance.saveCustomArtwork(
      songId: songId,
      albumId: albumId,
      artworkPath: null,
    );
  }
}

