import '../apex_database.dart';
import '../../../core/constants/app_constants.dart';

class HistoryDao {
  final ApexDatabase _db;
  HistoryDao(this._db);

  Future<void> recordPlay(int songId) async {
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;

    // Check if entry exists today
    final existing = await db.query(
      'history',
      where: 'song_id = ?',
      whereArgs: [songId],
      limit: 1,
    );

    if (existing.isEmpty) {
      await db.insert('history', {
        'song_id': songId,
        'played_at': now,
        'play_count': 1,
      });
    } else {
      final id = existing.first['id'] as int;
      final count = existing.first['play_count'] as int;
      await db.update(
        'history',
        {'played_at': now, 'play_count': count + 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    }

    // Trim old entries
    await _trimHistory(db);
  }

  Future<void> _trimHistory(dynamic db) async {
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM history'),
    ) ?? 0;

    if (count > AppConstants.recentlyPlayedLimit * 2) {
      await db.rawDelete('''
        DELETE FROM history WHERE id NOT IN (
          SELECT id FROM history ORDER BY played_at DESC LIMIT ${AppConstants.recentlyPlayedLimit * 2}
        )
      ''');
    }
  }

  Future<List<int>> getRecentlyPlayedIds({int limit = 20}) async {
    final db = await _db.database;
    final rows = await db.query(
      'history',
      orderBy: 'played_at DESC',
      limit: limit,
    );
    return rows.map((r) => r['song_id'] as int).toList();
  }

  Future<Map<int, int>> getPlayCounts() async {
    final db = await _db.database;
    final rows = await db.query('history');
    return {for (final r in rows) r['song_id'] as int: r['play_count'] as int};
  }

  Future<Map<int, DateTime>> getLastPlayedDates() async {
    final db = await _db.database;
    final rows = await db.query('history');
    return {
      for (final r in rows)
        r['song_id'] as int:
            DateTime.fromMillisecondsSinceEpoch(r['played_at'] as int),
    };
  }

  /// Songs not played in [days] days — for Rediscover
  Future<List<int>> getRediscoverIds({int days = 30, int limit = 20}) async {
    final db = await _db.database;
    final threshold = DateTime.now()
        .subtract(Duration(days: days))
        .millisecondsSinceEpoch;

    // Songs in history but not played recently
    final rows = await db.rawQuery('''
      SELECT song_id FROM history
      WHERE played_at < ?
      ORDER BY play_count DESC
      LIMIT ?
    ''', [threshold, limit]);
    return rows.map((r) => r['song_id'] as int).toList();
  }

  Future<void> clearHistory() async {
    final db = await _db.database;
    await db.delete('history');
  }
}

// ignore: avoid_classes_with_only_static_members
class Sqflite {
  static int? firstIntValue(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return null;
    final first = rows.first;
    if (first.isEmpty) return null;
    return first.values.first as int?;
  }
}
