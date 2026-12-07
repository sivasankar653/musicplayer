import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../../core/constants/app_constants.dart';

class ApexDatabase {
  ApexDatabase._();
  static final ApexDatabase instance = ApexDatabase._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, AppConstants.databaseName);

    return openDatabase(
      path,
      version: AppConstants.databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS lyrics_cache (
            track_key TEXT PRIMARY KEY,
            song_id INTEGER,
            title TEXT,
            artist TEXT,
            album TEXT,
            plain_lyrics TEXT,
            synced_lyrics TEXT,
            lines TEXT,
            sync_type TEXT,
            provider TEXT,
            fetched_at INTEGER NOT NULL,
            has_lyrics INTEGER NOT NULL,
            is_telugu INTEGER NOT NULL,
            offset_ms INTEGER DEFAULT 0
          )
        ''');

        try {
          await db.execute('ALTER TABLE lyrics_cache ADD COLUMN offset_ms INTEGER DEFAULT 0');
        } catch (_) {}

        await db.execute('''
          CREATE TABLE IF NOT EXISTS song_overrides (
            song_id INTEGER PRIMARY KEY,
            title TEXT,
            artist TEXT,
            album TEXT,
            genre TEXT,
            year INTEGER,
            track_number INTEGER
          )
        ''');

        // Migrate existing song_overrides table if columns missing
        try {
          await db.execute('ALTER TABLE song_overrides ADD COLUMN genre TEXT');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE song_overrides ADD COLUMN year INTEGER');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE song_overrides ADD COLUMN track_number INTEGER');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE song_overrides ADD COLUMN artwork_path TEXT');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE song_overrides ADD COLUMN album_id INTEGER');
        } catch (_) {}

        await db.execute('''
          CREATE TABLE IF NOT EXISTS excluded_folders (
            path TEXT PRIMARY KEY,
            folder_name TEXT NOT NULL,
            added_at INTEGER NOT NULL
          )
        ''');
      },
    );
  }

  Future<void> saveSongOverride({
    required int songId,
    required String title,
    required String artist,
    required String album,
    String? genre,
    int? year,
    int? trackNumber,
  }) async {
    final db = await database;
    final existing = await db.query(
      'song_overrides',
      columns: ['artwork_path', 'album_id'],
      where: 'song_id = ?',
      whereArgs: [songId],
      limit: 1,
    );
    await db.insert(
      'song_overrides',
      {
        'song_id': songId,
        'title': title,
        'artist': artist,
        'album': album,
        'genre': genre,
        'year': year,
        'track_number': trackNumber,
        if (existing.isNotEmpty) ...{
          'artwork_path': existing.first['artwork_path'],
          'album_id': existing.first['album_id'],
        },
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveCustomArtwork({
    required int songId,
    int? albumId,
    required String? artworkPath,
  }) async {
    final db = await database;
    final existing = await db.query(
      'song_overrides',
      where: 'song_id = ?',
      whereArgs: [songId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await db.update(
        'song_overrides',
        {
          'artwork_path': artworkPath,
          if (albumId != null && albumId > 0) 'album_id': albumId,
        },
        where: 'song_id = ?',
        whereArgs: [songId],
      );
    } else {
      await db.insert(
        'song_overrides',
        {
          'song_id': songId,
          'artwork_path': artworkPath,
          if (albumId != null && albumId > 0) 'album_id': albumId,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<List<Map<String, dynamic>>> getAllCustomArtworks() async {
    final db = await database;
    return db.query(
      'song_overrides',
      columns: ['song_id', 'album_id', 'artwork_path'],
      where: 'artwork_path IS NOT NULL AND artwork_path != ""',
    );
  }

  Future<List<Map<String, dynamic>>> getAllCachedLyrics() async {
    final db = await database;
    return db.query(
      'lyrics_cache',
      where: 'has_lyrics = 1 AND song_id IS NOT NULL AND song_id > 0',
      orderBy: 'fetched_at DESC',
    );
  }

  Future<Map<int, Map<String, dynamic>>> getAllSongOverrides() async {
    final db = await database;
    final rows = await db.query('song_overrides');
    final map = <int, Map<String, dynamic>>{};
    for (final r in rows) {
      final id = r['song_id'] as int;
      map[id] = {
        'title': (r['title'] as String?) ?? '',
        'artist': (r['artist'] as String?) ?? '',
        'album': (r['album'] as String?) ?? '',
        'genre': r['genre'] as String?,
        'year': r['year'] as int?,
        'track_number': r['track_number'] as int?,
      };
    }
    return map;
  }

  Future<List<String>> getExcludedFolders() async {
    final db = await database;
    final rows = await db.query('excluded_folders', columns: ['path']);
    return rows.map((r) => r['path'] as String).toList();
  }

  Future<void> addExcludedFolder(String path, {String? folderName}) async {
    final db = await database;
    final cleanPath = path.replaceAll('\\', '/');
    final name = folderName ?? cleanPath.split('/').last;
    await db.insert(
      'excluded_folders',
      {
        'path': cleanPath,
        'folder_name': name,
        'added_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> removeExcludedFolder(String path) async {
    final db = await database;
    final cleanPath = path.replaceAll('\\', '/');
    await db.delete(
      'excluded_folders',
      where: 'path = ? OR path = ?',
      whereArgs: [path, cleanPath],
    );
  }

  Future<void> clearExcludedFolders() async {
    final db = await database;
    await db.delete('excluded_folders');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE favorites (
        song_id INTEGER PRIMARY KEY,
        added_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        song_id INTEGER NOT NULL,
        played_at INTEGER NOT NULL,
        play_count INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_history_song_id ON history(song_id)
    ''');

    await db.execute('''
      CREATE TABLE playlists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playlist_songs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        playlist_id INTEGER NOT NULL,
        song_id INTEGER NOT NULL,
        position INTEGER NOT NULL,
        added_at INTEGER NOT NULL,
        FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_playlist_songs_playlist ON playlist_songs(playlist_id)
    ''');

    await db.execute('''
      CREATE TABLE search_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        query TEXT NOT NULL UNIQUE,
        searched_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Future migrations go here
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
