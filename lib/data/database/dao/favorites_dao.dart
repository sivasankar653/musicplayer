import 'package:sqflite/sqflite.dart';
import '../apex_database.dart';

class FavoritesDao {
  final ApexDatabase _db;
  FavoritesDao(this._db);

  Future<Set<int>> getAllFavoriteIds() async {
    final db = await _db.database;
    final rows = await db.query('favorites');
    return rows.map((r) => r['song_id'] as int).toSet();
  }

  Future<bool> isFavorite(int songId) async {
    final db = await _db.database;
    final rows = await db.query(
      'favorites',
      where: 'song_id = ?',
      whereArgs: [songId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> addFavorite(int songId) async {
    final db = await _db.database;
    await db.insert(
      'favorites',
      {'song_id': songId, 'added_at': DateTime.now().millisecondsSinceEpoch},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> removeFavorite(int songId) async {
    final db = await _db.database;
    await db.delete('favorites', where: 'song_id = ?', whereArgs: [songId]);
  }

  Future<void> toggleFavorite(int songId) async {
    if (await isFavorite(songId)) {
      await removeFavorite(songId);
    } else {
      await addFavorite(songId);
    }
  }

  Future<List<int>> getFavoriteIds() async {
    final db = await _db.database;
    final rows = await db.query('favorites', orderBy: 'added_at DESC');
    return rows.map((r) => r['song_id'] as int).toList();
  }
}
