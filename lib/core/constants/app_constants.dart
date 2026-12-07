// APEX Music Player — App Constants
// Change these to rebrand the app before release.

class AppConstants {
  AppConstants._();

  static const String appName = 'APEX';
  static const String appTagline = 'Your Music · Your Moment';
  static const String appVersion = '1.0.0';
  static const String appBuildNumber = '1';

  // Android application ID — change before publishing to Play Store
  static const String applicationId = 'com.apex.musicplayer';

  // Notification channel
  static const String notificationChannelId = 'com.apex.musicplayer.audio';
  static const String notificationChannelName = 'APEX Audio Playback';

  // Database
  static const String databaseName = 'apex_library.db';
  static const int databaseVersion = 1;

  // Shared preference keys
  static const String keyThemeMode = 'theme_mode';
  static const String keyAccentColorValue = 'accent_color_value';
  static const String keyVisualizerMode = 'visualizer_mode';
  static const String keyVisualizerQuality = 'visualizer_quality';
  static const String keyAnimationsEnabled = 'animations_enabled';
  static const String keyGaplessPlayback = 'gapless_playback';
  static const String keyDefaultSort = 'default_sort';
  static const String keyLastPlayedSongId = 'last_played_song_id';
  static const String keyLastPlayedPosition = 'last_played_position';
  static const String keyRepeatMode = 'repeat_mode';
  static const String keyShuffleEnabled = 'shuffle_enabled';

  // Limits
  static const int recentlyPlayedLimit = 30;
  static const int recentlyAddedLimit = 20;
  static const int searchHistoryLimit = 10;
  static const int rediscoverDaysThreshold = 30;

  // Artwork cache
  static const int artworkSize = 512;
  static const int thumbnailSize = 128;
}
