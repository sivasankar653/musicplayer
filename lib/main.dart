import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'audio/audio_handler.dart';
import 'core/constants/app_constants.dart';
import 'data/repositories/custom_artwork_store.dart';
import 'data/repositories/playback_session_repository.dart';
import 'shared/providers/infrastructure_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Edge-to-edge display
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  // Non-blocking system UI setup so startup never stalls before runApp
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Initialize SharedPreferences
  final prefs = await SharedPreferences.getInstance();
  final sessionRepo = PlaybackSessionRepository(prefs);

  // Initialize AudioService with a strict timeout & fallback so a stale Android
  // background service binder can never freeze the app on the splash screen.
  late final ApexAudioHandler audioHandler;
  try {
    audioHandler = await AudioService.init<ApexAudioHandler>(
      builder: () => ApexAudioHandler(sessionRepository: sessionRepo),
      config: AudioServiceConfig(
        androidNotificationChannelId: AppConstants.notificationChannelId,
        androidNotificationChannelName: AppConstants.notificationChannelName,
        androidNotificationOngoing: true,
        androidShowNotificationBadge: true,
        androidNotificationClickStartsActivity: true,
        androidStopForegroundOnPause: false,
        notificationColor: const Color(0xFF7B5CF0),
      ),
    ).timeout(const Duration(seconds: 3));
  } catch (e) {
    debugPrint('[main] AudioService.init failed or timed out ($e); using fallback handler');
    audioHandler = ApexAudioHandler(sessionRepository: sessionRepo);
  }
  audioHandler.attachSessionRepository(sessionRepo);

  // Run app immediately so the UI is rendered without being blocked by permission dialogs
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        audioHandlerProvider.overrideWithValue(audioHandler),
        playbackSessionRepositoryProvider.overrideWithValue(sessionRepo),
      ],
      child: const ApexApp(),
    ),
  );

  // Post-startup initialization: custom artwork cache, permissions, and session restoration
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await CustomArtworkStore.instance.ensureLoaded();
    try {
      await _requestPermissions().timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('[main] Permission check error: $e');
    }

    final savedSession = sessionRepo.loadSession();
    if (savedSession != null && savedSession.snapshotQueue.isNotEmpty) {
      if (audioHandler.currentSong == null) {
        try {
          await audioHandler.restoreSession(
            queue: savedSession.snapshotQueue,
            queueIndex: savedSession.queueIndex,
            position: Duration(milliseconds: savedSession.positionMs),
            shuffle: savedSession.isShuffle,
            repeatMode: savedSession.repeatMode,
          );
          final savedSpeed = prefs.getDouble('playback_speed') ?? 1.0;
          if (savedSpeed != 1.0) {
            await audioHandler.setSpeed(savedSpeed);
          }
        } catch (e) {
          debugPrint('[main] Error restoring playback session: $e');
        }
      }
    }
  });
}

Future<void> _requestPermissions() async {
  // Android 13+ uses READ_MEDIA_AUDIO
  final audioStatus = await Permission.audio.status;
  if (!audioStatus.isGranted) {
    await Permission.audio.request();
  }

  // Android 12 and below
  final storageStatus = await Permission.storage.status;
  if (!storageStatus.isGranted) {
    await Permission.storage.request();
  }

  // Android 13+ notification permission
  final notifStatus = await Permission.notification.status;
  if (!notifStatus.isGranted) {
    await Permission.notification.request();
  }
}
