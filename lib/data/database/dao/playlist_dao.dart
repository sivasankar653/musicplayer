import 'package:sqflite/sqflite.dart';
import '../apex_database.dart';
import '../models/playlist_db_model.dart';

class PlaylistDao {
  final ApexDatabase _db;
  PlaylistDao(this._db);

  Future<int> createPlaylist(String name, {String? description}) async {
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.insert('playlists', {
      'name': name,
      'description': description,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> renamePlaylist(int id, String name) async {
    final db = await _db.database;
    await db.update(
      'playlists',
      {'name': name, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deletePlaylist(int id) async {
    final db = await _db.database;
    await db.delete('playlists', where: 'id = ?', whereArgs: [id]);
    await db.delete('playlist_songs', where: 'playlist_id = ?', whereArgs: [id]);
  }

  Future<List<PlaylistDbModel>> getAllPlaylists() async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT p.*, COUNT(ps.id) as song_count
      FROM playlists p
      LEFT JOIN playlist_songs ps ON ps.playlist_id = p.id
      GROUP BY p.id
      ORDER BY p.updated_at DESC
    ''');
    return rows.map(PlaylistDbModel.fromMap).toList();
  }

  Future<PlaylistDbModel?> getPlaylist(int id) async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT p.*, COUNT(ps.id) as song_count
      FROM playlists p
      LEFT JOIN playlist_songs ps ON ps.playlist_id = p.id
      WHERE p.id = ?
      GROUP BY p.id
    ''', [id]);
    return rows.isEmpty ? null : PlaylistDbModel.fromMap(rows.first);
  }

  Future<List<int>> getSongIdsForPlaylist(int playlistId) async {
    final db = await _db.database;
    final rows = await db.query(
      'playlist_songs',
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
      orderBy: 'position ASC',
    );
    return rows.map((r) => r['song_id'] as int).toList();
  }

  Future<void> addSongToPlaylist(int playlistId, int songId) async {
    final db = await _db.database;
    final maxPos = await db.rawQuery(
      'SELECT MAX(position) as m FROM playlist_songs WHERE playlist_id = ?',
      [playlistId],
    );
    final nextPos = ((maxPos.first['m'] as int?) ?? -1) + 1;
    await db.insert('playlist_songs', {
      'playlist_id': playlistId,
      'song_id': songId,
      'position': nextPos,
      'added_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.update(
      'playlists',
      {'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [playlistId],
    );
  }

  Future<void> removeSongFromPlaylist(int playlistId, int songId) async {
    final db = await _db.database;
    await db.delete(
      'playlist_songs',
      where: 'playlist_id = ? AND song_id = ?',
      whereArgs: [playlistId, songId],
    );
  }

  Future<void> reorderSongs(int playlistId, List<int> orderedSongIds) async {
    final db = await _db.database;
    final batch = db.batch();
    for (var i = 0; i < orderedSongIds.length; i++) {
      batch.update(
        'playlist_songs',
        {'position': i},
        where: 'playlist_id = ? AND song_id = ?',
        whereArgs: [playlistId, orderedSongIds[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<bool> isSongInPlaylist(int playlistId, int songId) async {
    final db = await _db.database;
    final rows = await db.query(
      'playlist_songs',
      where: 'playlist_id = ? AND song_id = ?',
      whereArgs: [playlistId, songId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }
}
