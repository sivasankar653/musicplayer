// APEX unified app models
// Named with 'Apex' prefix to avoid clashes with on_audio_query exports.

class ApexSong {
  const ApexSong({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumId,
    required this.artistId,
    required this.duration,
    required this.path,
    required this.dateAdded,
    this.trackNumber,
    this.genre,
    this.year,
    this.size,
    this.playCount = 0,
    this.lastPlayedAt,
    this.isFavorite = false,
  });

  final int id;
  final String title;
  final String artist;
  final String album;
  final int albumId;
  final int artistId;
  final Duration duration;
  final String path;
  final DateTime dateAdded;
  final int? trackNumber;
  final String? genre;
  final int? year;
  final int? size;
  final int playCount;
  final DateTime? lastPlayedAt;
  final bool isFavorite;

  String get displayTitle => title.isNotEmpty ? title : _filenameWithoutExtension;
  String get displayArtist => artist.isNotEmpty ? artist : 'Unknown Artist';
  String get displayAlbum => album.isNotEmpty ? album : 'Unknown Album';

  String get _filenameWithoutExtension {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  ApexSong copyWith({
    int? id,
    String? title,
    String? artist,
    String? album,
    int? albumId,
    int? artistId,
    Duration? duration,
    String? path,
    DateTime? dateAdded,
    int? trackNumber,
    String? genre,
    int? year,
    int? size,
    int? playCount,
    DateTime? lastPlayedAt,
    bool? isFavorite,
  }) {
    return ApexSong(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      albumId: albumId ?? this.albumId,
      artistId: artistId ?? this.artistId,
      duration: duration ?? this.duration,
      path: path ?? this.path,
      dateAdded: dateAdded ?? this.dateAdded,
      trackNumber: trackNumber ?? this.trackNumber,
      genre: genre ?? this.genre,
      year: year ?? this.year,
      size: size ?? this.size,
      playCount: playCount ?? this.playCount,
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }

  @override
  bool operator ==(Object other) => other is ApexSong && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class ApexAlbum {
  const ApexAlbum({
    required this.id,
    required this.name,
    required this.artist,
    required this.songCount,
    this.firstYear,
  });

  final int id;
  final String name;
  final String artist;
  final int songCount;
  final int? firstYear;

  String get displayName => name.isNotEmpty ? name : 'Unknown Album';
  String get displayArtist => artist.isNotEmpty ? artist : 'Unknown Artist';
}

class ApexArtist {
  const ApexArtist({
    required this.id,
    required this.name,
    required this.songCount,
    required this.albumCount,
  });

  final int id;
  final String name;
  final int songCount;
  final int albumCount;

  String get displayName => name.isNotEmpty ? name : 'Unknown Artist';
}

class ApexGenre {
  const ApexGenre({
    required this.id,
    required this.name,
    required this.songCount,
  });

  final int id;
  final String name;
  final int songCount;
}
