import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../../audio/audio_effects_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/repositories/custom_artwork_store.dart';
import '../../shared/providers/infrastructure_providers.dart';
import '../../shared/providers/theme_provider.dart';
import '../../shared/widgets/apex_switch.dart';
import '../../shared/widgets/artwork_widget.dart';
import '../lyrics/providers/lyrics_state_provider.dart';
import '../player/player_provider.dart';
import '../player/providers/artwork_palette_provider.dart';

enum VisualizerMode { spectrum, circle, wave, particles, fan, liquidEnergy }
enum VisualizerQuality { low, medium, high }
enum LiquidParticleType { droplet, flow, energy, ambient }

final visualizerModeProvider =
    StateProvider<VisualizerMode>((_) => VisualizerMode.liquidEnergy);
final visualizerQualityProvider =
    StateProvider<VisualizerQuality>((_) => VisualizerQuality.medium);
final visualizerShowArtProvider =
    StateProvider<bool>((_) => true);
final fanSpeedProvider =
    StateProvider<double>((_) => 0.70);
final particleDensityProvider =
    StateProvider<double>((_) => 0.65);
final particleSizeProvider =
    StateProvider<double>((_) => 0.50);
final liquidFlowIntensityProvider =
    StateProvider<double>((_) => 0.75);
final motionSensitivityProvider =
    StateProvider<double>((_) => 0.80);
final deviceMotionEnabledProvider =
    StateProvider<bool>((_) => true);

class LiquidParticle {
  double x = 0.0;
  double y = 0.0;
  double vx = 0.0;
  double vy = 0.0;
  double radius = 3.0;
  double baseRadius = 3.0;
  double alpha = 1.0;
  double life = 0.0;
  double maxLife = 3.0;
  Color color = const Color(0xFF00E5FF);
  LiquidParticleType type = LiquidParticleType.droplet;
  double mass = 1.0;
  double noisePhase = 0.0;
  bool isRainbow = false;
}

enum CenterHolePhase {
  idle,
  swallowing,
  waitingEmpty,
}

class ActiveBlackHole {
  ActiveBlackHole({
    required this.center,
    required this.maxRadius,
    this.maxDuration = 3.0,
  });

  final Offset center;
  final double maxRadius;
  final double maxDuration;
  double age = 0.0;
  bool isDispersed = false;

  bool get isBigHole => maxRadius >= 75.0;

  double get currentRadius {
    final progress = (age / maxDuration).clamp(0.0, 1.0);
    if (progress < 0.15) {
      return maxRadius * (progress / 0.15);
    } else if (progress > 0.80) {
      return maxRadius * ((1.0 - progress) / 0.20);
    }
    return maxRadius;
  }

  // Intense concentrated light flare for smaller holes
  double get shiningIntensity {
    if (isBigHole) return 0.0;
    final progress = (age / maxDuration).clamp(0.0, 1.0);
    if (progress > 0.45) {
      return ((progress - 0.45) / 0.55).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  double get pullStrength {
    final progress = (age / maxDuration).clamp(0.0, 1.0);
    if (isBigHole) return 2.2;
    if (progress > 0.70) return 1.8;
    return 1.2;
  }
}

// Backwards compatibility alias for existing code
typedef FanParticle = LiquidParticle;

class VisualizerScreen extends ConsumerStatefulWidget {
  const VisualizerScreen({super.key, this.embeddedMode = false});

  final bool embeddedMode;

  @override
  ConsumerState<VisualizerScreen> createState() => _VisualizerScreenState();
}

class _VisualizerScreenState extends ConsumerState<VisualizerScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  double _fanAngle = 0.0;
  double _currentVelocity = 0.0;
  double _targetVelocity = 0.0;
  DateTime _lastTickTime = DateTime.now();

  // Sensors & Motion Interaction
  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<UserAccelerometerEvent>? _userAccelSub;
  double _targetTiltX = 0.0;
  double _targetTiltY = 0.0;
  double _smoothTiltX = 0.0;
  double _smoothTiltY = 0.0;
  double _motionImpulseX = 0.0;
  double _motionImpulseY = 0.0;

  // Touch & Attractor Interaction
  Offset _touchDelta = Offset.zero;
  Offset _currentTouchPos = Offset.zero;
  bool _touchActive = false;
  bool _showSettings = false;

  // Black Hole & Interaction States
  CenterHolePhase _centerHolePhase = CenterHolePhase.idle;
  double _centerBlackHoleTime = 0.0;
  double _waitingEmptyTimer = 0.0;
  DateTime? _lastHapticVibrationTime;
  final List<ActiveBlackHole> _activeBlackHoles = [];
  final List<Offset> _gesturePoints = [];

  // Fan Physical Vibration on Touch (High Intensity)
  double _fanVibration = 0.0;
  double _fanVibrationPhase = 0.0;

  // Audio Analysis smoothing
  double _smoothBass = 0.0;
  double _smoothMid = 0.0;
  double _smoothHigh = 0.0;
  double _smoothSoundEnergy = 0.0;

  // Simulation particle pool & dynamic device performance scaling
  final List<LiquidParticle> _liquidParticles = [];
  final math.Random _rng = math.Random();
  Size _lastCanvasSize = const Size(360, 480);
  double _avgFrameMs = 16.6;
  double _perfScale = 0.85;

  void _triggerFanTouchFeedback(Offset touchPos, Offset fanCenter, Color primary, Color secondary) {
    _fanVibration = 2.8; // High-intensity mechanical vibration
    _fanVibrationPhase = 0.0;

    // Triple rapid heavy impact sequence for powerful physical vibration
    try {
      HapticFeedback.heavyImpact();
      Future.delayed(const Duration(milliseconds: 35), () {
        try { HapticFeedback.heavyImpact(); } catch (_) {}
      });
      Future.delayed(const Duration(milliseconds: 75), () {
        try { HapticFeedback.mediumImpact(); } catch (_) {}
      });
    } catch (_) {}

    // Dynamic burst scaled to device performance
    final burstCount = (160 * _perfScale).round().clamp(50, 220);
    for (int i = 0; i < burstCount; i++) {
      final p = LiquidParticle()
        ..type = LiquidParticleType.energy
        ..x = touchPos.dx
        ..y = touchPos.dy
        ..life = 0.0
        ..maxLife = 1.2 + _rng.nextDouble() * 1.8
        ..baseRadius = 1.6 + _rng.nextDouble() * 2.2
        ..radius = 1.6
        ..mass = 0.35;
      final angle = _rng.nextDouble() * 2 * math.pi;
      final speed = 180.0 + _rng.nextDouble() * 420.0;
      p.vx = math.cos(angle) * speed;
      p.vy = math.sin(angle) * speed;
      p.color = _rng.nextBool()
          ? primary
          : (_rng.nextBool() ? secondary : Colors.white);
      _liquidParticles.add(p);
    }
  }

  void _spawnCircleBlackHole(Offset center, double radius, Color primary, Color secondary) {
    if (_activeBlackHoles.length >= 2) return;
    _activeBlackHoles.add(ActiveBlackHole(
      center: center,
      maxRadius: radius.clamp(35.0, 180.0),
    ));
    try {
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  void _triggerSupernovaEmission(Offset center, Color primary, Color secondary) {
    try {
      HapticFeedback.heavyImpact();
      Future.delayed(const Duration(milliseconds: 40), () {
        try { HapticFeedback.heavyImpact(); } catch (_) {}
      });
    } catch (_) {}

    // Concentrated light burst scaled to device performance
    final count = (140 * _perfScale).round().clamp(45, 190);
    for (int i = 0; i < count; i++) {
      final p = LiquidParticle()
        ..type = LiquidParticleType.energy
        ..x = center.dx + (_rng.nextDouble() - 0.5) * 8.0
        ..y = center.dy + (_rng.nextDouble() - 0.5) * 8.0
        ..life = 0.0
        ..maxLife = 1.6 + _rng.nextDouble() * 2.2
        ..baseRadius = 1.5 + _rng.nextDouble() * 2.2
        ..radius = 1.5
        ..mass = 0.35;
      final angle = _rng.nextDouble() * 2 * math.pi;
      final speed = 150.0 + _rng.nextDouble() * 450.0;
      p.vx = math.cos(angle) * speed;
      p.vy = math.sin(angle) * speed;
      final hue = _rng.nextDouble() * 360.0;
      p.color = HSVColor.fromAHSV(1.0, hue, 0.95, 1.0).toColor();
      p.isRainbow = true;
      _liquidParticles.add(p);
    }
  }

  void _triggerCenterReplenish(Offset center, Color primary, Color secondary) {
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
    final count = (100 * _perfScale).round().clamp(35, 140);
    for (int i = 0; i < count; i++) {
      final p = LiquidParticle()
        ..type = LiquidParticleType.flow
        ..x = center.dx + (_rng.nextDouble() - 0.5) * 24.0
        ..y = center.dy + (_rng.nextDouble() - 0.5) * 24.0
        ..life = 0.0
        ..maxLife = 2.0 + _rng.nextDouble() * 2.5
        ..baseRadius = 1.2 + _rng.nextDouble() * 1.6
        ..radius = 1.2
        ..mass = 0.6;
      final angle = _rng.nextDouble() * 2 * math.pi;
      final speed = 70.0 + _rng.nextDouble() * 220.0;
      p.vx = math.cos(angle) * speed;
      p.vy = math.sin(angle) * speed;
      p.color = _rng.nextBool() ? primary : secondary;
      _liquidParticles.add(p);
    }
  }

  void _triggerRainbowEjection(Offset center) {
    try {
      HapticFeedback.heavyImpact();
      Future.delayed(const Duration(milliseconds: 40), () {
        try { HapticFeedback.heavyImpact(); } catch (_) {}
      });
    } catch (_) {}

    // Rainbow Eruption from Center scaled to device performance
    final count = (180 * _perfScale).round().clamp(60, 240);
    for (int i = 0; i < count; i++) {
      final p = LiquidParticle()
        ..type = LiquidParticleType.energy
        ..x = center.dx + (_rng.nextDouble() - 0.5) * 6.0
        ..y = center.dy + (_rng.nextDouble() - 0.5) * 6.0
        ..life = 0.0
        ..maxLife = 2.2 + _rng.nextDouble() * 2.5
        ..baseRadius = 1.6 + _rng.nextDouble() * 2.4
        ..radius = 1.6
        ..mass = 0.35;
      final angle = (i / count) * 2 * math.pi + (_rng.nextDouble() - 0.5) * 0.2;
      final speed = 120.0 + _rng.nextDouble() * 460.0;
      p.vx = math.cos(angle) * speed;
      p.vy = math.sin(angle) * speed;
      final hue = (i * (360.0 / count)) % 360.0;
      p.color = HSVColor.fromAHSV(1.0, hue, 0.95, 1.0).toColor();
      p.isRainbow = true;
      _liquidParticles.add(p);
    }
  }

  void _checkCircleGesture(Color primary, Color secondary) {
    if (_gesturePoints.length < 14) return;
    final first = _gesturePoints.first;
    final last = _gesturePoints.last;
    final closeDist = (first - last).distance;

    if (closeDist < 60.0) {
      double pathLen = 0.0;
      double minX = double.infinity, maxX = -double.infinity;
      double minY = double.infinity, maxY = -double.infinity;
      for (int i = 0; i < _gesturePoints.length; i++) {
        final pt = _gesturePoints[i];
        if (pt.dx < minX) minX = pt.dx;
        if (pt.dx > maxX) maxX = pt.dx;
        if (pt.dy < minY) minY = pt.dy;
        if (pt.dy > maxY) maxY = pt.dy;
        if (i > 0) {
          pathLen += (_gesturePoints[i] - _gesturePoints[i - 1]).distance;
        }
      }

      final boxW = maxX - minX;
      final boxH = maxY - minY;
      if (pathLen > 120.0 && boxW > 35.0 && boxH > 35.0 && boxW < 360.0 && boxH < 360.0) {
        final aspect = boxW / boxH;
        if (aspect > 0.38 && aspect < 2.6) {
          final center = Offset((minX + maxX) / 2, (minY + maxY) / 2);
          final radius = (boxW + boxH) / 4.0;
          _spawnCircleBlackHole(center, radius, primary, secondary);
          _gesturePoints.clear();
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPersistedSettings();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    _animController.addListener(_onFrameTick);
    _animController.repeat();
    _initAudioAnalysis();
    _updateSensorListeners();
  }

  void _loadPersistedSettings() {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final speed = prefs.getDouble('visualizer_fan_speed');
      if (speed != null) ref.read(fanSpeedProvider.notifier).state = speed;

      final density = prefs.getDouble('visualizer_particle_density');
      if (density != null) ref.read(particleDensityProvider.notifier).state = density;

      final pSize = prefs.getDouble('visualizer_particle_size');
      if (pSize != null) ref.read(particleSizeProvider.notifier).state = pSize;

      final flow = prefs.getDouble('visualizer_liquid_flow');
      if (flow != null) ref.read(liquidFlowIntensityProvider.notifier).state = flow;

      final motion = prefs.getDouble('visualizer_motion_sensitivity');
      if (motion != null) ref.read(motionSensitivityProvider.notifier).state = motion;

      final devMotion = prefs.getBool('visualizer_device_motion');
      if (devMotion != null) ref.read(deviceMotionEnabledProvider.notifier).state = devMotion;

      final qualityIdx = prefs.getInt('visualizer_quality');
      if (qualityIdx != null && qualityIdx >= 0 && qualityIdx < VisualizerQuality.values.length) {
        ref.read(visualizerQualityProvider.notifier).state = VisualizerQuality.values[qualityIdx];
      }

      final showArt = prefs.getBool('visualizer_show_art');
      if (showArt != null) ref.read(visualizerShowArtProvider.notifier).state = showArt;

      final modeIdx = prefs.getInt('visualizer_mode');
      if (modeIdx != null && modeIdx >= 0 && modeIdx < VisualizerMode.values.length) {
        ref.read(visualizerModeProvider.notifier).state = VisualizerMode.values[modeIdx];
      }
    } catch (_) {}
  }

  void _updateSensorListeners() {
    final enabled = ref.read(deviceMotionEnabledProvider);
    if (!enabled) {
      _stopSensorListeners();
      _targetTiltX = 0.0;
      _targetTiltY = 0.0;
      return;
    }

    _stopSensorListeners();
    try {
      _accelSub = accelerometerEventStream().listen((event) {
        if (!mounted) return;
        // Map phone tilt into normalized 2D liquid gravity vector:
        // Tilt right (event.x < 0) -> liquid flows right (+x)
        // Tilt left (event.x > 0) -> liquid flows left (-x)
        // Tilt down (event.y > 0) -> liquid flows down (+y)
        // Tilt up (event.y < 0) -> liquid flows up (-y)
        final rawX = (-event.x / 9.80665).clamp(-1.2, 1.2);
        final rawY = (event.y / 9.80665).clamp(-1.2, 1.2);

        // Neutral deadzone when phone is flat on table
        final mag = math.sqrt(rawX * rawX + rawY * rawY);
        if (mag < 0.08) {
          _targetTiltX = 0.0;
          _targetTiltY = 0.0;
        } else {
          _targetTiltX = rawX;
          _targetTiltY = rawY;
        }
      }, onError: (_) {});

      _userAccelSub = userAccelerometerEventStream().listen((event) {
        if (!mounted) return;
        // Dynamic transient movement / inertia jerk
        final dynX = (-event.x / 14.0).clamp(-1.8, 1.8);
        final dynY = (event.y / 14.0).clamp(-1.8, 1.8);
        _motionImpulseX = (_motionImpulseX + dynX * 0.45).clamp(-2.5, 2.5);
        _motionImpulseY = (_motionImpulseY + dynY * 0.45).clamp(-2.5, 2.5);
      }, onError: (_) {});
    } catch (_) {}
  }

  void _stopSensorListeners() {
    _accelSub?.cancel();
    _accelSub = null;
    _userAccelSub?.cancel();
    _userAccelSub = null;
  }

  void _initAudioAnalysis() {
    final audioHandler = ref.read(audioHandlerProvider);
    final sessId = audioHandler.androidAudioSessionId;
    if (sessId != null && sessId > 0) {
      AudioEffectsService().attachAudioSession(sessId);
    }
  }

  void _injectTouchForce(Offset pos, Offset delta) {
    if (_liquidParticles.isEmpty) return;
    for (final p in _liquidParticles) {
      final dx = p.x - pos.dx;
      final dy = p.y - pos.dy;
      final distSq = dx * dx + dy * dy;
      if (distSq < 120 * 120) {
        final dist = math.sqrt(distSq).clamp(1.0, 120.0);
        final factor = (1.0 - (dist / 120.0));
        p.vx += delta.dx * 8.0 * factor;
        p.vy += delta.dy * 8.0 * factor;
      }
    }
  }

  void _onFrameTick() {
    final now = DateTime.now();
    final elapsedMs = now.difference(_lastTickTime).inMicroseconds / 1000.0;
    final dt = (elapsedMs / 1000.0).clamp(0.001, 0.05);
    _lastTickTime = now;

    // Dynamic device performance scaling: track rolling frame time (ignore huge pauses >120ms)
    if (elapsedMs > 1.0 && elapsedMs < 120.0) {
      _avgFrameMs = (_avgFrameMs * 0.90) + (elapsedMs * 0.10);
      if (_avgFrameMs > 23.0) {
        // Device struggling (<43 FPS): throttle particles & max RPM down smoothly
        _perfScale = (_perfScale - 0.75 * dt).clamp(0.35, 1.15);
      } else if (_avgFrameMs < 15.0) {
        // Device running smoothly (>=65 FPS): allow scaling up
        _perfScale = (_perfScale + 0.20 * dt).clamp(0.35, 1.15);
      }
    }

    final isPlaying = ref.read(isPlayingProvider);
    final fanSpeedSetting = ref.read(fanSpeedProvider);
    final fftAsync = ref.read(realFftStreamProvider);
    final fftData = fftAsync.asData?.value ?? const <double>[];

    // Compute audio bands
    double rawBass = 0.0;
    double rawMid = 0.0;
    double rawHigh = 0.0;
    double rawOverall = 0.0;

    if (fftData.isNotEmpty) {
      rawOverall = (fftData.fold(0.0, (s, e) => s + e) / fftData.length).clamp(0.0, 1.0);
      final bassCount = math.min(4, fftData.length);
      rawBass = (fftData.sublist(0, bassCount).fold(0.0, (s, e) => s + e) / bassCount).clamp(0.0, 1.0);
      if (fftData.length > 4) {
        final midEnd = math.min(13, fftData.length);
        rawMid = (fftData.sublist(4, midEnd).fold(0.0, (s, e) => s + e) / (midEnd - 4)).clamp(0.0, 1.0);
      }
      if (fftData.length > 13) {
        final highEnd = math.min(32, fftData.length);
        rawHigh = (fftData.sublist(13, highEnd).fold(0.0, (s, e) => s + e) / (highEnd - 13)).clamp(0.0, 1.0);
      }
    } else if (isPlaying) {
      final t = _animController.value * 2 * math.pi;
      rawBass = 0.35 + 0.30 * (math.sin(t * 2)).abs();
      rawMid = 0.25 + 0.20 * (math.sin(t * 4 + 1)).abs();
      rawHigh = 0.20 + 0.25 * (math.cos(t * 6)).abs();
      rawOverall = (rawBass + rawMid + rawHigh) / 3.0;
    }

    _smoothBass += (rawBass - _smoothBass) * (8.0 * dt).clamp(0.0, 1.0);
    _smoothMid += (rawMid - _smoothMid) * (9.0 * dt).clamp(0.0, 1.0);
    _smoothHigh += (rawHigh - _smoothHigh) * (10.0 * dt).clamp(0.0, 1.0);
    _smoothSoundEnergy += (rawOverall - _smoothSoundEnergy) * (9.0 * dt).clamp(0.0, 1.0);

    // Sound-reactive continuous fan angular rotation physics (dynamically scaled to device FPS)
    if (isPlaying) {
      final musicDrive = (_smoothBass * 0.75 + _smoothSoundEnergy * 0.25).clamp(0.0, 1.0);
      final maxRpm = (600.0 + (fanSpeedSetting * 7400.0)) * _perfScale.clamp(0.50, 1.05);
      // Base idle spin + dynamic surge from music beats and bass drops
      final targetRpm = (350.0 + (maxRpm - 350.0) * (0.12 + musicDrive * 0.88) * (1.0 + _smoothBass * 0.25))
          .clamp(200.0, 9200.0);
      _targetVelocity = targetRpm * (2 * math.pi / 60.0);
    } else {
      _targetVelocity = 0.0;
    }

    final accelRate = isPlaying ? 3.0 : 4.0;
    _currentVelocity += (_targetVelocity - _currentVelocity) * (accelRate * dt).clamp(0.0, 1.0);

    // Make fan rotate visibly CLOCKWISE
    if (_currentVelocity.abs() > 0.0001) {
      _fanAngle = (_fanAngle - _currentVelocity * dt) % (2 * math.pi);
    }

    // Physical vibration damping from touch
    if (_fanVibration > 0.001) {
      _fanVibrationPhase += dt * 55.0;
      _fanVibration *= math.pow(0.04, dt);
    } else {
      _fanVibration = 0.0;
    }

    // Motion sensor smoothing & impulse decay
    _smoothTiltX += (_targetTiltX - _smoothTiltX) * (7.0 * dt).clamp(0.0, 1.0);
    _smoothTiltY += (_targetTiltY - _smoothTiltY) * (7.0 * dt).clamp(0.0, 1.0);
    _motionImpulseX *= math.pow(0.08, dt);
    _motionImpulseY *= math.pow(0.08, dt);

    // Extract current song album art palette for particle coloring
    final currentSong = ref.read(currentSongProvider);
    final hasCustomArt = currentSong != null &&
        CustomArtworkStore.instance.getPath(songId: currentSong.id) != null;
    final paletteId = currentSong == null
        ? 0
        : (hasCustomArt
            ? currentSong.id
            : (currentSong.albumId > 0 ? currentSong.albumId : currentSong.id));
    final paletteAsync = ref.read(artworkPaletteProvider(paletteId));
    final palette = paletteAsync.asData?.value ?? ArtworkPalette.defaultPalette;
    final isCustomPalette =
        paletteAsync.asData?.value != null && !palette.isDefault;
    final themeState = ref.read(themeProvider);

    final albumPrimary = isCustomPalette ? palette.primary : themeState.accentColor;
    final albumSecondary = isCustomPalette
        ? palette.secondary
        : HSLColor.fromColor(themeState.accentColor)
            .withHue((HSLColor.fromColor(themeState.accentColor).hue + 35.0) % 360.0)
            .withLightness(0.55)
            .toColor();
    final mode = ref.read(visualizerModeProvider);

    // Active Black Hole Lifecycles in Fan Mode
    for (int b = _activeBlackHoles.length - 1; b >= 0; b--) {
      final bh = _activeBlackHoles[b];
      bh.age += dt;
      if (bh.age >= bh.maxDuration && !bh.isDispersed) {
        bh.isDispersed = true;
        final w = _lastCanvasSize.width > 50 ? _lastCanvasSize.width : 360.0;
        final h = _lastCanvasSize.height > 50 ? _lastCanvasSize.height : 800.0;
        final center = Offset(w / 2, h * 0.40);

        if (!bh.isBigHole) {
          // Smaller hole concentrated with shining light: bursts with supernova animation!
          _triggerSupernovaEmission(bh.center, albumPrimary, albumSecondary);
        } else {
          // Big hole: particles were swallowed and disappeared into the void!
          // New particles emit freshly from the fan center hub after 2-3 seconds:
          _triggerCenterReplenish(center, albumPrimary, albumSecondary);
        }
        _activeBlackHoles.removeAt(b);
      }
    }

    // Liquid Energy Mode Center Black Hole State Machine
    if (mode == VisualizerMode.liquidEnergy) {
      final w = _lastCanvasSize.width > 50 ? _lastCanvasSize.width : 360.0;
      final h = _lastCanvasSize.height > 50 ? _lastCanvasSize.height : 800.0;
      final center = Offset(w / 2, h * 0.40);

      if (_centerHolePhase == CenterHolePhase.swallowing) {
        _centerBlackHoleTime += dt;
        // Continuous vibration while holding and swallowing particles
        final now = DateTime.now();
        if (_lastHapticVibrationTime == null ||
            now.difference(_lastHapticVibrationTime!).inMilliseconds >= 80) {
          _lastHapticVibrationTime = now;
          try {
            HapticFeedback.lightImpact();
          } catch (_) {}
        }

        // When all particles on screen are swallowed into the center
        if (_liquidParticles.isEmpty) {
          _centerHolePhase = CenterHolePhase.waitingEmpty;
          _waitingEmptyTimer = 0.0;
        }
      } else if (_centerHolePhase == CenterHolePhase.waitingEmpty) {
        _waitingEmptyTimer += dt;
        _centerBlackHoleTime += dt;
        // Escalating vibration during the 1-second pause
        final now = DateTime.now();
        if (_lastHapticVibrationTime == null ||
            now.difference(_lastHapticVibrationTime!).inMilliseconds >= 65) {
          _lastHapticVibrationTime = now;
          try {
            HapticFeedback.mediumImpact();
          } catch (_) {}
        }

        // After 1 second empty: with vibration all rainbow colors will come out!
        if (_waitingEmptyTimer >= 1.0) {
          _centerHolePhase = CenterHolePhase.idle;
          _triggerRainbowEjection(center);
        }
      }
    }

    // Update liquid particle simulation
    _updateLiquidSimulation(dt, albumPrimary, albumSecondary, mode);
  }

  void _updateLiquidSimulation(double dt, Color primary, Color secondary, VisualizerMode mode) {
    final quality = ref.read(visualizerQualityProvider);
    final density = ref.read(particleDensityProvider);
    final flowIntensity = ref.read(liquidFlowIntensityProvider);
    final motionSens = ref.read(motionSensitivityProvider);
    final devMotion = ref.read(deviceMotionEnabledProvider);

    // Reduced 50% base particle counts + dynamic device performance scaling (_perfScale)
    final maxAllowed = switch (quality) {
      VisualizerQuality.low => 500,
      VisualizerQuality.medium => 1100,
      VisualizerQuality.high => 1850,
    };
    final minBase = switch (quality) {
      VisualizerQuality.low => 280,
      VisualizerQuality.medium => 650,
      VisualizerQuality.high => 1100,
    };
    final activeTarget = ((minBase + (density * (maxAllowed - minBase))) * _perfScale)
        .round()
        .clamp(120, 2200);

    final w = _lastCanvasSize.width > 50 ? _lastCanvasSize.width : 360.0;
    final h = _lastCanvasSize.height > 50 ? _lastCanvasSize.height : 800.0;
    final center = Offset(w / 2, h * 0.40);
    final fanRadius = (w * 0.32) / 2.0;

    // Check if particles are currently draining/swallowed
    final isLiquidDraining = (mode == VisualizerMode.liquidEnergy &&
        (_centerHolePhase == CenterHolePhase.swallowing ||
         _centerHolePhase == CenterHolePhase.waitingEmpty));
    final hasActiveBigHole = (mode == VisualizerMode.fan && _activeBlackHoles.any((b) => b.isBigHole));

    // Only auto-replenish pool if not draining in center black hole or big hole
    if (!isLiquidDraining && !hasActiveBigHole) {
      while (_liquidParticles.length < activeTarget) {
        _liquidParticles.add(_spawnLiquidParticle(center, fanRadius, w, h, primary, secondary));
      }
    }

    // Shrink particle pool if density setting lowered
    if (!isLiquidDraining && _liquidParticles.length > activeTarget + 100) {
      _liquidParticles.removeRange(activeTarget, _liquidParticles.length);
    }

    // External directional liquid force vector (Tilt gravity + motion impulse)
    double extAx = 0.0;
    double extAy = 0.0;
    if (devMotion) {
      extAx = (_smoothTiltX + _motionImpulseX) * 640.0 * motionSens;
      extAy = (_smoothTiltY + _motionImpulseY) * 640.0 * motionSens;
    } else if (_touchActive) {
      extAx = (_touchDelta.dx * 18.0).clamp(-300.0, 300.0);
      extAy = (_touchDelta.dy * 18.0).clamp(-300.0, 300.0);
    }

    final t = _animController.value * 2 * math.pi;
    final currentRpm = (_currentVelocity * 60.0 / (2 * math.pi)).abs();
    final rpmRatio = (currentRpm / 8000.0).clamp(0.0, 1.0);

    for (int i = 0; i < _liquidParticles.length; i++) {
      final p = _liquidParticles[i];
      p.life += dt;
      if (p.life >= p.maxLife) {
        if (isLiquidDraining || hasActiveBigHole) {
          _liquidParticles.removeAt(i);
          i--;
          continue;
        }
        _respawnLiquidParticle(p, center, fanRadius, w, h, primary, secondary);
        continue;
      }

      // Smooth opacity fading
      final progress = p.life / p.maxLife;
      p.alpha = math.sin(progress * math.pi).clamp(0.0, 1.0);

      final dx = p.x - center.dx;
      final dy = p.y - center.dy;
      final r = math.sqrt(dx * dx + dy * dy).clamp(0.1, 900.0);

      if (mode == VisualizerMode.fan) {
        // 1. Solid aerodynamic fan blade barrier: NO particles can cross or enter the fan!
        final bladeOuterRadius = fanRadius * 1.05;
        if (r <= bladeOuterRadius) {
          final nx = r > 0.01 ? dx / r : 1.0;
          final ny = r > 0.01 ? dy / r : 0.0;
          // Impeller barrier: immediately eject strictly outside the rotating fan blade radius
          p.x = center.dx + nx * (bladeOuterRadius + 3.0);
          p.y = center.dy + ny * (bladeOuterRadius + 3.0);

          // Centrifugal blade strike: throws particles outward radially + clockwise tangentially
          final throwRadial = 320.0 + (rpmRatio * 580.0) + _rng.nextDouble() * 120.0;
          final throwTangential = 260.0 + (rpmRatio * 480.0);
          // Clockwise tangential vector: (-ny, nx)
          p.vx = nx * throwRadial + (-ny) * throwTangential;
          p.vy = ny * throwRadial + (nx) * throwTangential;
        }

        // 2. Active Black Holes in Fan Mode (Real ingestion into black hole)
        bool swallowedByBlackHole = false;
        for (final bh in _activeBlackHoles) {
          final bhDx = p.x - bh.center.dx;
          final bhDy = p.y - bh.center.dy;
          final bhR = math.sqrt(bhDx * bhDx + bhDy * bhDy).clamp(0.1, 900.0);
          final curRadius = bh.currentRadius;

          if (curRadius > 2.0 && bhR < (bh.isBigHole ? w * 1.5 : w * 0.90)) {
            final pullStrength = bh.pullStrength;
            final inwardPull = (850.0 / (bhR * 0.018 + 1.0)) * pullStrength * flowIntensity;
            final swirlPull = (600.0 / (bhR * 0.016 + 1.0)) * pullStrength * flowIntensity;
            p.vx -= (bhDx / bhR) * inwardPull * dt;
            p.vy -= (bhDy / bhR) * inwardPull * dt;
            p.vx += (-bhDy / bhR) * swirlPull * dt;
            p.vy += (bhDx / bhR) * swirlPull * dt;

            // REAL INGESTION: Particle actually enters the black hole and disappears!
            if (bhR < curRadius * 0.55) {
              _liquidParticles.removeAt(i);
              i--;
              swallowedByBlackHole = true;
              break;
            }
          }
        }
        if (swallowedByBlackHole) continue;

        // Fan Airflow Field: Tangential Clockwise Swirl / Vortex Force
        final vortexReach = w * 0.95;
        if (r < vortexReach) {
          final falloff = (1.0 - (r / vortexReach)).clamp(0.0, 1.0);
          final swirlMag = (80.0 + rpmRatio * 440.0) * flowIntensity * (fanRadius / (r + 24.0)) * falloff;
          // Clockwise tangential vector: (-dy/r, dx/r)
          final ux = -dy / r;
          final uy = dx / r;
          p.vx += ux * swirlMag * dt;
          p.vy += uy * swirlMag * dt;
        }

        // Music-Reactive Radial Pulse Wave (Bass beat bursts)
        if (_smoothBass > 0.15 && r < w * 0.75) {
          final bassMag = _smoothBass * 180.0 * (fanRadius / (r + 35.0));
          p.vx += (dx / r) * bassMag * dt;
          p.vy += (dy / r) * bassMag * dt;
        }
      } else if (mode == VisualizerMode.liquidEnergy) {
        if (_centerHolePhase == CenterHolePhase.swallowing ||
            _centerHolePhase == CenterHolePhase.waitingEmpty) {
          // Center Black Hole Singularity: ALL particles sucked inside with continuous vibration
          final inwardPull = (1100.0 / (r * 0.016 + 1.0)) * flowIntensity;
          final swirlPull = (700.0 / (r * 0.014 + 1.0)) * flowIntensity;
          p.vx -= (dx / r) * inwardPull * dt;
          p.vy -= (dy / r) * inwardPull * dt;
          p.vx += (-dy / r) * swirlPull * dt;
          p.vy += (dx / r) * swirlPull * dt;

          // Particle enters center singularity -> completely swallowed!
          if (r < 28.0) {
            _liquidParticles.removeAt(i);
            i--;
            continue;
          }
        } else if (_touchActive) {
          // Interactive Magnetic Touch Attractor (Reference Image 2)
          final tdx = p.x - _currentTouchPos.dx;
          final tdy = p.y - _currentTouchPos.dy;
          final tr = math.sqrt(tdx * tdx + tdy * tdy).clamp(1.0, 800.0);
          final pull = (460.0 / (tr * 0.035 + 1.0)).clamp(35.0, 560.0) * flowIntensity;
          p.vx -= (tdx / tr) * pull * dt;
          p.vy -= (tdy / tr) * pull * dt;
          p.vx += (-tdy / tr) * (pull * 1.35) * dt;
          p.vy += (tdx / tr) * (pull * 1.35) * dt;
        } else {
          // Symmetrical 4-Lobe Magnetic Butterfly Vortex Field (Reference Image 1)
          final theta = math.atan2(dy, dx);
          final butterfly = math.sin(2 * theta);
          final radialForce = butterfly * (75.0 + _smoothBass * 180.0) * flowIntensity;
          final tangForce = (math.cos(2 * theta) * 110.0 + 50.0) * flowIntensity;
          p.vx += ((dx / r) * radialForce + (-dy / r) * tangForce) * dt;
          p.vy += ((dy / r) * radialForce + (dx / r) * tangForce) * dt;
        }
      }

      // Ambient Fluid Turbulence (Harmonic curl noise)
      final turbMag = 20.0 * (1.0 + _smoothMid * 0.8) * (p.type == LiquidParticleType.flow ? 1.5 : 1.0);
      p.vx += math.sin(0.018 * p.y + t + p.noisePhase) * turbMag * dt;
      p.vy += math.cos(0.018 * p.x + t + p.noisePhase) * turbMag * dt;

      // External Tilt & Motion Inertia
      final massFactor = (1.0 / p.mass);
      p.vx += extAx * massFactor * dt;
      p.vy += extAy * massFactor * dt;

      // Fluid Drag (Viscosity)
      p.vx *= (1.0 - (0.92 * dt));
      p.vy *= (1.0 - (0.92 * dt));

      // Integrate Position
      p.x += p.vx * dt;
      p.y += p.vy * dt;

      // Container Wall Boundary Sloshing (Soft bounce & damp)
      const pad = 8.0;
      if (p.x < pad) {
        p.x = pad;
        p.vx = -p.vx * 0.40;
      } else if (p.x > w - pad) {
        p.x = w - pad;
        p.vx = -p.vx * 0.40;
      }
      if (p.y < pad) {
        p.y = pad;
        p.vy = -p.vy * 0.40;
      } else if (p.y > h - pad) {
        p.y = h - pad;
        p.vy = -p.vy * 0.40;
      }
    }
  }

  LiquidParticle _spawnLiquidParticle(Offset center, double fanRadius, double w, double h, Color primary, Color secondary) {
    final p = LiquidParticle();
    _respawnLiquidParticle(p, center, fanRadius, w, h, primary, secondary);
    p.life = _rng.nextDouble() * p.maxLife; // Stagger initial lifetimes
    return p;
  }

  void _respawnLiquidParticle(LiquidParticle p, Offset center, double fanRadius, double w, double h, Color primary, Color secondary) {
    final randVal = _rng.nextDouble();
    p.life = 0.0;
    p.noisePhase = _rng.nextDouble() * 2 * math.pi;

    final tColor = _rng.nextDouble();
    final baseColor = tColor < 0.50
        ? primary
        : (tColor < 0.88 ? secondary : Color.lerp(primary, Colors.white, 0.75)!);

    if (randVal < 0.40) {
      // Type A: Micro Liquid Droplets (thousands of sparkling tiny droplets)
      p.type = LiquidParticleType.droplet;
      p.maxLife = 2.0 + _rng.nextDouble() * 2.5;
      p.baseRadius = 1.0 + _rng.nextDouble() * 1.5;
      p.radius = p.baseRadius;
      p.mass = 0.8 + _rng.nextDouble() * 0.4;
      p.x = _rng.nextDouble() * w;
      p.y = _rng.nextDouble() * h;
      p.vx = (_rng.nextDouble() - 0.5) * 24.0;
      p.vy = (_rng.nextDouble() - 0.5) * 24.0;
      p.color = baseColor;
    } else if (randVal < 0.70) {
      // Type B: Flow Particles (vortices and curved trajectories)
      p.type = LiquidParticleType.flow;
      p.maxLife = 1.8 + _rng.nextDouble() * 2.2;
      p.baseRadius = 1.2 + _rng.nextDouble() * 1.6;
      p.radius = p.baseRadius;
      p.mass = 0.65 + _rng.nextDouble() * 0.35;
      final angle = _rng.nextDouble() * 2 * math.pi;
      final dist = fanRadius * (0.8 + _rng.nextDouble() * 2.2);
      p.x = center.dx + dist * math.cos(angle);
      p.y = center.dy + dist * math.sin(angle);
      final currentRpm = (_currentVelocity * 60.0 / (2 * math.pi)).abs();
      final rpmRatio = (currentRpm / 8000.0).clamp(0.0, 1.0);
      final spinSpeed = (40.0 + rpmRatio * 180.0).clamp(25.0, 240.0);
      p.vx = -math.sin(angle) * spinSpeed + (_rng.nextDouble() - 0.5) * 20.0;
      p.vy = math.cos(angle) * spinSpeed + (_rng.nextDouble() - 0.5) * 20.0;
      p.color = baseColor;
    } else if (randVal < 0.90) {
      // Type C: Energy Particles (bursting directly from rotating fan blade tips)
      p.type = LiquidParticleType.energy;
      p.maxLife = 1.0 + _rng.nextDouble() * 1.5;
      p.baseRadius = 1.4 + _rng.nextDouble() * 2.0;
      p.radius = p.baseRadius;
      p.mass = 0.4;
      final bladeIdx = _rng.nextInt(4);
      final bladeAngle = _fanAngle + (bladeIdx * math.pi / 2);
      p.x = center.dx + fanRadius * math.cos(bladeAngle);
      p.y = center.dy + fanRadius * math.sin(bladeAngle);
      final currentRpm = (_currentVelocity * 60.0 / (2 * math.pi)).abs();
      final rpmRatio = (currentRpm / 8000.0).clamp(0.0, 1.0);
      final emitSpeed = 70.0 + (rpmRatio * 250.0) + _rng.nextDouble() * 60.0;
      p.vx = math.cos(bladeAngle) * emitSpeed - math.sin(bladeAngle) * emitSpeed * 0.4;
      p.vy = math.sin(bladeAngle) * emitSpeed + math.cos(bladeAngle) * emitSpeed * 0.4;
      p.color = bladeIdx % 2 == 0 ? primary : secondary;
    } else {
      // Type D: Ambient Deep Particles (slow floating depth)
      p.type = LiquidParticleType.ambient;
      p.maxLife = 3.0 + _rng.nextDouble() * 3.5;
      p.baseRadius = 1.6 + _rng.nextDouble() * 2.4;
      p.radius = p.baseRadius;
      p.mass = 1.5;
      p.x = _rng.nextDouble() * w;
      p.y = _rng.nextDouble() * h;
      p.vx = (_rng.nextDouble() - 0.5) * 12.0;
      p.vy = (_rng.nextDouble() - 0.5) * 12.0;
      p.color = baseColor.withAlpha(160);
    }
  }

  Future<void> _setPreferenceDouble(String key, double val, StateProvider<double> provider) async {
    ref.read(provider.notifier).state = val;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setDouble(key, val);
  }

  Future<void> _setPreferenceBool(String key, bool val, StateProvider<bool> provider) async {
    ref.read(provider.notifier).state = val;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(key, val);
  }

  @override
  void dispose() {
    _stopSensorListeners();
    _animController.removeListener(_onFrameTick);
    _animController.dispose();
    super.dispose();
  }

  Future<void> _setMode(VisualizerMode m) async {
    ref.read(visualizerModeProvider.notifier).state = m;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setInt('visualizer_mode', m.index);
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(visualizerModeProvider);
    final quality = ref.watch(visualizerQualityProvider);
    final showArt = ref.watch(visualizerShowArtProvider);
    final isPlaying = ref.watch(isPlayingProvider);
    final currentSong = ref.watch(currentSongProvider);
    final fftAsync = ref.watch(realFftStreamProvider);
    final fftData = fftAsync.asData?.value ?? const <double>[];
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final themeState = ref.watch(themeProvider);
    final accent = themeState.accentColor;

    // Album Palette Extraction for Music-Themed Visualizer Colors
    final hasCustomArt = currentSong != null &&
        CustomArtworkStore.instance.getPath(songId: currentSong.id) != null;
    final paletteId = currentSong == null
        ? 0
        : (hasCustomArt
            ? currentSong.id
            : (currentSong.albumId > 0 ? currentSong.albumId : currentSong.id));
    final paletteAsync = ref.watch(artworkPaletteProvider(paletteId));
    final palette = paletteAsync.asData?.value ?? ArtworkPalette.defaultPalette;
    final isCustomPalette =
        paletteAsync.asData?.value != null && !palette.isDefault;

    final albumPrimary = isCustomPalette ? palette.primary : accent;
    final albumSecondary = isCustomPalette
        ? palette.secondary
        : HSLColor.fromColor(accent)
            .withHue((HSLColor.fromColor(accent).hue + 35.0) % 360.0)
            .withLightness(0.55)
            .toColor();

    // Active Synchronized Lyrics Resolution (Only display if song has line synchronization)
    final lyricsState = ref.watch(lyricsProvider);
    final positionAsync = ref.watch(positionProvider);
    final position = positionAsync.value ?? Duration.zero;

    String? activeLyricLine;
    if (lyricsState.hasLyrics && lyricsState.isSynchronized) {
      final lyrics = lyricsState.lyrics;
      if (lyrics != null && lyrics.lines.isNotEmpty) {
        final activeIdx = lyrics.getActiveLineIndex(position + lyricsState.timeOffset);
        if (activeIdx >= 0 && activeIdx < lyrics.lines.length) {
          final lineText = lyrics.lines[activeIdx].text.trim();
          if (lineText.isNotEmpty) {
            activeLyricLine = lineText;
          }
        }
      }
    }

    final fanSpeed = ref.watch(fanSpeedProvider);
    final particleDensity = ref.watch(particleDensityProvider);
    final particleSize = ref.watch(particleSizeProvider);
    final liquidFlow = ref.watch(liquidFlowIntensityProvider);
    final motionSens = ref.watch(motionSensitivityProvider);
    final deviceMotion = ref.watch(deviceMotionEnabledProvider);

    final canvasLayer = GestureDetector(
              onDoubleTapDown: (details) {
                if (mode == VisualizerMode.fan) {
                  _spawnCircleBlackHole(details.localPosition, 65.0, albumPrimary, albumSecondary);
                }
              },
              onLongPressStart: (details) {
                if (mode == VisualizerMode.fan) {
                  final fanCenter = Offset(_lastCanvasSize.width / 2, _lastCanvasSize.height * 0.40);
                  final dist = (details.localPosition - fanCenter).distance;
                  final fanRadius = (_lastCanvasSize.width * 0.32) / 2.0;
                  if (dist > fanRadius * 1.1) {
                    _spawnCircleBlackHole(details.localPosition, 85.0, albumPrimary, albumSecondary);
                  }
                }
              },
              child: Listener(
                onPointerDown: (e) {
                  _touchActive = true;
                  _touchDelta = Offset.zero;
                  _currentTouchPos = e.localPosition;

                  final center = Offset(_lastCanvasSize.width / 2, _lastCanvasSize.height * 0.40);
                  final dist = (e.localPosition - center).distance;

                  if (mode == VisualizerMode.liquidEnergy) {
                    // Holding at middle in liquid energy -> Gravitational Black Hole
                    if (dist <= 110.0) {
                      _centerHolePhase = CenterHolePhase.swallowing;
                      _centerBlackHoleTime = 0.0;
                      _waitingEmptyTimer = 0.0;
                      try {
                        HapticFeedback.heavyImpact();
                      } catch (_) {}
                    }
                  } else if (mode == VisualizerMode.fan) {
                    final fanDiameter = _lastCanvasSize.width * 0.32;
                    final fanRadius = fanDiameter / 2.0;
                    if (dist <= fanRadius * 1.35) {
                      _triggerFanTouchFeedback(e.localPosition, center, albumPrimary, albumSecondary);
                    } else {
                      _gesturePoints.clear();
                      _gesturePoints.add(e.localPosition);
                    }
                  }
                },
                onPointerMove: (e) {
                  _touchActive = true;
                  _touchDelta = e.delta;
                  _currentTouchPos = e.localPosition;
                  _injectTouchForce(e.localPosition, e.delta);

                  if (mode == VisualizerMode.fan) {
                    _gesturePoints.add(e.localPosition);
                    if (_gesturePoints.length > 40) {
                      _gesturePoints.removeAt(0);
                    }
                    _checkCircleGesture(albumPrimary, albumSecondary);
                  }
                },
                onPointerUp: (_) {
                  _touchActive = false;
                  _touchDelta = Offset.zero;
                  if (mode == VisualizerMode.liquidEnergy) {
                    final center = Offset(_lastCanvasSize.width / 2, _lastCanvasSize.height * 0.40);
                    if (_centerHolePhase == CenterHolePhase.swallowing) {
                      if (_liquidParticles.isEmpty) {
                        _centerHolePhase = CenterHolePhase.idle;
                        _triggerRainbowEjection(center);
                      } else {
                        _centerHolePhase = CenterHolePhase.idle;
                      }
                    } else if (_centerHolePhase == CenterHolePhase.waitingEmpty) {
                      _centerHolePhase = CenterHolePhase.idle;
                      _triggerRainbowEjection(center);
                    }
                  }
                  _gesturePoints.clear();
                },
                onPointerCancel: (_) {
                  _touchActive = false;
                  _touchDelta = Offset.zero;
                  _centerHolePhase = CenterHolePhase.idle;
                  _gesturePoints.clear();
                },
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _lastCanvasSize = Size(constraints.maxWidth, constraints.maxHeight);
                  final center = Offset(constraints.maxWidth / 2, constraints.maxHeight * 0.40);

                  return Stack(
                    children: [
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _animController,
                          builder: (context, _) {
                            return _buildVisualizer(
                              mode,
                              quality,
                              isPlaying,
                              showArt,
                              fftData,
                              _fanAngle,
                              albumPrimary,
                              albumSecondary,
                              particleSize,
                            );
                          },
                        ),
                      ),

                      // Dedicated Concentric Central Album Artwork Placement
                      if (showArt && currentSong != null)
                        () {
                          final fanVibrationOffset = (mode == VisualizerMode.fan && _fanVibration > 0.001)
                              ? Offset(
                                  math.sin(_fanVibrationPhase) * 6.5 * _fanVibration,
                                  math.cos(_fanVibrationPhase * 1.4) * 4.5 * _fanVibration,
                                )
                              : Offset.zero;

                          final hubDiameter = switch (mode) {
                            VisualizerMode.fan =>
                              ((constraints.maxWidth * 0.32) * 0.44).clamp(46.0, 64.0),
                            VisualizerMode.liquidEnergy => 96.0,
                            VisualizerMode.circle => 124.0,
                            VisualizerMode.wave || VisualizerMode.particles => 104.0,
                            VisualizerMode.spectrum => 90.0,
                          };

                          final left = (center.dx + fanVibrationOffset.dx) - hubDiameter / 2;
                          final top = mode == VisualizerMode.spectrum
                              ? constraints.maxHeight * 0.12
                              : (center.dy + fanVibrationOffset.dy) - hubDiameter / 2;

                          return Positioned(
                            left: left,
                            top: top,
                            width: hubDiameter,
                            height: hubDiameter,
                            child: IgnorePointer(
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: albumPrimary.withAlpha(isPlaying ? 160 : 70),
                                      blurRadius: mode == VisualizerMode.liquidEnergy ? 32 : 18,
                                      spreadRadius: mode == VisualizerMode.liquidEnergy ? 4 : 2,
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: ArtworkWidget(
                                    id: currentSong.albumId,
                                    songId: currentSong.id,
                                    type: ArtworkType.ALBUM,
                                    size: hubDiameter,
                                    borderRadius: hubDiameter / 2,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }(),

                      // Floating Active Synchronized Lyric Line (Only when song has line synchronization)
                      if (activeLyricLine != null)
                        Positioned(
                          left: AppSpacing.base,
                          right: AppSpacing.base,
                          top: constraints.maxHeight * 0.58,
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 320),
                              transitionBuilder: (child, anim) => FadeTransition(
                                opacity: anim,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0.0, 0.4),
                                    end: Offset.zero,
                                  ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                                  child: child,
                                ),
                              ),
                              child: Container(
                                key: ValueKey(activeLyricLine),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.black.withAlpha(140),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: albumPrimary.withAlpha(120),
                                    width: 1.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: albumPrimary.withAlpha(60),
                                      blurRadius: 16,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.music_note_rounded, size: 16, color: albumPrimary),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        activeLyricLine,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: -0.2,
                                          shadows: [
                                            Shadow(color: Colors.black, blurRadius: 6),
                                          ],
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          );

    if (widget.embeddedMode) {
      return ColoredBox(
        color: const Color(0xFF07070D),
        child: canvasLayer,
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF07070D),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ─── Layer 0: Full-Screen Interactive Visualization Canvas ─────────
          Positioned.fill(child: canvasLayer),

          // ─── Layer 1: Top App Bar Overlay (Transparent) ─────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.base,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_rounded,
                          color: AppColors.textPrimaryDark),
                      onPressed: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        } else {
                          context.go('/home');
                        }
                      },
                    ),
                    const Expanded(
                      child: Text(
                        'Liquid Visualizer',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded,
                          color: AppColors.textPrimaryDark),
                      color: const Color(0xFF1A1A2E),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'reset',
                          child: Text(
                            'Reset Settings',
                            style: TextStyle(color: AppColors.textPrimaryDark),
                          ),
                        ),
                      ],
                      onSelected: (val) {
                        if (val == 'reset') {
                          ref.read(visualizerModeProvider.notifier).state =
                              VisualizerMode.liquidEnergy;
                          ref.read(visualizerQualityProvider.notifier).state =
                              VisualizerQuality.medium;
                          ref.read(visualizerShowArtProvider.notifier).state = true;
                          _setPreferenceDouble('visualizer_fan_speed', 0.75, fanSpeedProvider);
                          _setPreferenceDouble('visualizer_particle_density', 0.65, particleDensityProvider);
                          _setPreferenceDouble('visualizer_particle_size', 0.50, particleSizeProvider);
                          _setPreferenceDouble('visualizer_liquid_flow', 0.75, liquidFlowIntensityProvider);
                          _setPreferenceDouble('visualizer_motion_sensitivity', 0.80, motionSensitivityProvider);
                          _setPreferenceBool('visualizer_device_motion', true, deviceMotionEnabledProvider);
                          _updateSensorListeners();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ─── Layer 2: Transparent Glass Bottom Controls & Settings ──────────
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.base,
                AppSpacing.xs,
                AppSpacing.base,
                AppSpacing.xs + bottomInset,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withAlpha(75),
                    Colors.black.withAlpha(165),
                  ],
                  stops: const [0.0, 0.28, 1.0],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Row: VISUALIZATION STYLE & Collapsible Settings Toggle
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'VISUALIZATION STYLE',
                        style: TextStyle(
                          color: AppColors.textTertiaryDark,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.5,
                        ),
                      ),
                      if (mode == VisualizerMode.liquidEnergy || mode == VisualizerMode.fan)
                        GestureDetector(
                          onTap: () => setState(() => _showSettings = !_showSettings),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: _showSettings ? accent.withAlpha(55) : Colors.white.withAlpha(18),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _showSettings ? accent : Colors.white24,
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _showSettings ? Icons.close_rounded : Icons.tune_rounded,
                                  size: 13,
                                  color: _showSettings ? accent : Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _showSettings ? 'Close' : 'Fan Dynamics',
                                  style: TextStyle(
                                    color: _showSettings ? accent : Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Horizontal Scrolling Mode Bar (Transparent Glass Buttons)
                  SizedBox(
                    height: 68,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      children: [
                        _ModeButton(
                          customIcon: _LiquidEnergyButtonIcon(
                            color: mode == VisualizerMode.liquidEnergy
                                ? accent
                                : AppColors.textTertiaryDark,
                            size: 24,
                          ),
                          label: 'Liquid Energy',
                          selected: mode == VisualizerMode.liquidEnergy,
                          onTap: () => _setMode(VisualizerMode.liquidEnergy),
                        ),
                        const SizedBox(width: 8),
                        _ModeButton(
                          customIcon: _FanButtonIcon(
                            color: mode == VisualizerMode.fan
                                ? accent
                                : AppColors.textTertiaryDark,
                            size: 24,
                          ),
                          label: 'Fan',
                          selected: mode == VisualizerMode.fan,
                          onTap: () => _setMode(VisualizerMode.fan),
                        ),
                        const SizedBox(width: 8),
                        _ModeButton(
                          icon: Icons.equalizer_rounded,
                          label: 'Spectrum',
                          selected: mode == VisualizerMode.spectrum,
                          onTap: () => _setMode(VisualizerMode.spectrum),
                        ),
                        const SizedBox(width: 8),
                        _ModeButton(
                          icon: Icons.radio_button_unchecked_rounded,
                          label: 'Circle',
                          selected: mode == VisualizerMode.circle,
                          onTap: () => _setMode(VisualizerMode.circle),
                        ),
                        const SizedBox(width: 8),
                        _ModeButton(
                          icon: Icons.waves_rounded,
                          label: 'Wave',
                          selected: mode == VisualizerMode.wave,
                          onTap: () => _setMode(VisualizerMode.wave),
                        ),
                        const SizedBox(width: 8),
                        _ModeButton(
                          icon: Icons.blur_on_rounded,
                          label: 'Particles',
                          selected: mode == VisualizerMode.particles,
                          onTap: () => _setMode(VisualizerMode.particles),
                        ),
                      ],
                    ),
                  ),

                  // Collapsible Dynamic Sliders for Liquid Energy & Fan Modes
                  if (_showSettings && (mode == VisualizerMode.liquidEnergy || mode == VisualizerMode.fan)) ...[
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.35,
                      ),
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildSliderRow(
                              label: 'Fan Speed',
                              value: fanSpeed,
                              accent: accent,
                              customDisplayValue: '${(400 + fanSpeed * 7600).round()} RPM',
                              onChanged: (v) => _setPreferenceDouble('visualizer_fan_speed', v, fanSpeedProvider),
                            ),
                            _buildSliderRow(
                              label: 'Particle Density',
                              value: particleDensity,
                              accent: accent,
                              onChanged: (v) => _setPreferenceDouble('visualizer_particle_density', v, particleDensityProvider),
                            ),
                            _buildSliderRow(
                              label: 'Particle Size',
                              value: particleSize,
                              accent: accent,
                              onChanged: (v) => _setPreferenceDouble('visualizer_particle_size', v, particleSizeProvider),
                            ),
                            _buildSliderRow(
                              label: 'Liquid Flow Intensity',
                              value: liquidFlow,
                              accent: accent,
                              onChanged: (v) => _setPreferenceDouble('visualizer_liquid_flow', v, liquidFlowIntensityProvider),
                            ),
                            _buildSliderRow(
                              label: 'Motion Sensitivity',
                              value: motionSens,
                              accent: accent,
                              onChanged: (v) => _setPreferenceDouble('visualizer_motion_sensitivity', v, motionSensitivityProvider),
                            ),
                            const SizedBox(height: 4),

                            // Device Motion Sensor Toggle
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Device Motion & Tilt Interaction',
                                      style: TextStyle(
                                        color: AppColors.textPrimaryDark,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      deviceMotion ? 'Sensors active (tilt phone)' : 'Touch drag mode',
                                      style: const TextStyle(
                                        color: AppColors.textTertiaryDark,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                                ApexSwitch(
                                  value: deviceMotion,
                                  onChanged: (val) {
                                    _setPreferenceBool('visualizer_device_motion', val, deviceMotionEnabledProvider);
                                    _updateSensorListeners();
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),

                            // Visual Quality Row with Segmented Pill Control
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Visual Quality',
                                  style: TextStyle(
                                    color: AppColors.textSecondaryDark,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Container(
                                  height: 30,
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withAlpha(15),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white12,
                                      width: 0.5,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: VisualizerQuality.values.map((q) {
                                      final isSelected = quality == q;
                                      final label = switch (q) {
                                        VisualizerQuality.low => 'Low',
                                        VisualizerQuality.medium => 'Medium',
                                        VisualizerQuality.high => 'High',
                                      };
                                      return GestureDetector(
                                        onTap: () {
                                          ref.read(visualizerQualityProvider.notifier).state = q;
                                          final prefs = ref.read(sharedPreferencesProvider);
                                          prefs.setInt('visualizer_quality', q.index);
                                        },
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 180),
                                          padding: const EdgeInsets.symmetric(horizontal: 12),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: isSelected ? accent : Colors.transparent,
                                            borderRadius: BorderRadius.circular(14),
                                            boxShadow: isSelected
                                                ? [
                                                    BoxShadow(
                                                      color: accent.withAlpha(80),
                                                      blurRadius: 6,
                                                    ),
                                                  ]
                                                : null,
                                          ),
                                          child: Text(
                                            label,
                                            style: TextStyle(
                                              color: isSelected ? Colors.white : AppColors.textSecondaryDark,
                                              fontSize: 11,
                                              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  // Show Album Art Row with Switch
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Show Album Art',
                          style: TextStyle(
                            color: AppColors.textPrimaryDark,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        ApexSwitch(
                          value: showArt,
                          onChanged: (val) => _setPreferenceBool('visualizer_show_art', val, visualizerShowArtProvider),
                        ),
                      ],
                    ),
                  ),

                  // Bottom Playback Controls
                  if (currentSong != null) ...[
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: ArtworkWidget(
                            id: currentSong.albumId,
                            type: ArtworkType.ALBUM,
                            size: 40,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                currentSong.displayTitle,
                                style: const TextStyle(
                                  color: AppColors.textPrimaryDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                currentSong.displayArtist,
                                style: const TextStyle(
                                  color: AppColors.textTertiaryDark,
                                  fontSize: 11,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_previous_rounded,
                              size: 26, color: AppColors.textPrimaryDark),
                          onPressed: () =>
                              ref.read(playerProvider.notifier).previous(),
                        ),
                        IconButton(
                          icon: Icon(
                            isPlaying
                                ? Icons.pause_circle_filled_rounded
                                : Icons.play_circle_filled_rounded,
                            size: 36,
                            color: accent,
                          ),
                          onPressed: () {
                            if (isPlaying) {
                              ref.read(playerProvider.notifier).pause();
                            } else {
                              ref.read(playerProvider.notifier).play();
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_next_rounded,
                              size: 26, color: AppColors.textPrimaryDark),
                          onPressed: () =>
                              ref.read(playerProvider.notifier).next(),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSliderRow({
    required String label,
    required double value,
    required Color accent,
    required ValueChanged<double> onChanged,
    String? customDisplayValue,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 125,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textPrimaryDark,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(
                activeTrackColor: accent,
                inactiveTrackColor: AppColors.darkBorder,
                thumbColor: Colors.white,
                overlayColor: accent.withAlpha(40),
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                value: value,
                min: 0.0,
                max: 1.0,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 68,
            child: Text(
              customDisplayValue ?? '${(value * 100).round()}%',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.textSecondaryDark,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisualizer(
    VisualizerMode mode,
    VisualizerQuality quality,
    bool isPlaying,
    bool showArt,
    List<double> fftData,
    double fanAngle,
    Color primaryColor,
    Color secondaryColor,
    double particleSize,
  ) {
    return switch (mode) {
      VisualizerMode.spectrum => CustomPaint(
          painter: SpectrumPainter(
            animValue: _animController.value,
            isPlaying: isPlaying,
            quality: quality,
            hasAlbumArtAbove: showArt,
            fftData: fftData,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerMode.circle => CustomPaint(
          painter: CirclePainter(
            animValue: _animController.value,
            isPlaying: isPlaying,
            quality: quality,
            innerRadius: showArt ? 68.0 : 36.0,
            fftData: fftData,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerMode.wave => CustomPaint(
          painter: WavePainter(
            animValue: _animController.value,
            isPlaying: isPlaying,
            quality: quality,
            fftData: fftData,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerMode.particles => CustomPaint(
          painter: ParticlesPainter(
            animValue: _animController.value,
            isPlaying: isPlaying,
            quality: quality,
            fftData: fftData,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerMode.fan => CustomPaint(
          painter: FanVisualizerPainter(
            rotationAngle: fanAngle,
            currentVelocity: _currentVelocity,
            isPlaying: isPlaying,
            particles: _liquidParticles,
            primaryColor: primaryColor,
            secondaryColor: secondaryColor,
            particleSizeSetting: particleSize,
            tiltVector: Offset(_smoothTiltX + _motionImpulseX, _smoothTiltY + _motionImpulseY),
            soundEnergy: _smoothSoundEnergy,
            bassEnergy: _smoothBass,
            quality: quality,
            fftData: fftData,
            vibrationFactor: _fanVibration,
            vibrationPhase: _fanVibrationPhase,
            activeBlackHoles: _activeBlackHoles,
            gesturePoints: _gesturePoints,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerMode.liquidEnergy => CustomPaint(
          painter: LiquidEnergyFieldPainter(
            rotationAngle: fanAngle,
            isPlaying: isPlaying,
            particles: _liquidParticles,
            primaryColor: primaryColor,
            secondaryColor: secondaryColor,
            particleSizeSetting: particleSize,
            soundEnergy: _smoothSoundEnergy,
            bassEnergy: _smoothBass,
            quality: quality,
            fftData: fftData,
            touchActive: _touchActive,
            touchPos: _currentTouchPos,
            centerHolePhase: _centerHolePhase,
            centerBlackHoleTime: _centerBlackHoleTime,
          ),
          child: const SizedBox.expand(),
        ),
    };
  }
}

// ─── Visualizer Painters ──────────────────────────────────────────────────────

class SpectrumPainter extends CustomPainter {
  SpectrumPainter({
    required this.animValue,
    required this.isPlaying,
    this.quality = VisualizerQuality.medium,
    this.hasAlbumArtAbove = false,
    this.fftData = const <double>[],
  });

  final double animValue;
  final bool isPlaying;
  final VisualizerQuality quality;
  final bool hasAlbumArtAbove;
  final List<double> fftData;

  static final _rng = math.Random(42);
  static final _seeds = List.generate(64, (i) => _rng.nextDouble());

  @override
  void paint(Canvas canvas, Size size) {
    final barCount = switch (quality) {
      VisualizerQuality.low => 24,
      VisualizerQuality.medium => 40,
      VisualizerQuality.high => 60,
    };

    final barWidth = size.width / (barCount * 1.5);
    final spacing = (size.width - barWidth * barCount) / (barCount + 1);
    final paint = Paint()..style = PaintingStyle.fill;

    // Constrain height if album art disc is placed above
    final maxAvailableHeight = hasAlbumArtAbove
        ? size.height * 0.44
        : size.height * 0.82;

    final hasRealFft = isPlaying && fftData.isNotEmpty;

    for (int i = 0; i < barCount; i++) {
      final x = spacing + i * (barWidth + spacing);
      double normalizedFreq;

      if (hasRealFft) {
        final ratio = i / math.max(1, barCount - 1);
        final fftIndex = (ratio * (fftData.length - 1)).clamp(0, fftData.length - 1).round();
        final rawMag = fftData[fftIndex];
        normalizedFreq = (rawMag * 1.5).clamp(0.04, 1.0);
      } else {
        final seed = _seeds[i % _seeds.length];
        final harmonic1 = math.sin(animValue * math.pi * 2 * 2.1 + seed * math.pi * 2);
        final harmonic2 = math.cos(animValue * math.pi * 2 * 1.3 + (i / barCount) * math.pi * 3);
        final harmonic = ((harmonic1 * 0.6 + harmonic2 * 0.4) + 1.0) / 2.0;

        normalizedFreq = isPlaying
            ? (0.15 + harmonic * 0.75 * (0.35 + seed * 0.65))
            : 0.04;
      }

      final height = normalizedFreq * maxAvailableHeight;
      final t = i / barCount;

      final color = t < 0.5
          ? Color.lerp(AppColors.brandPurple, AppColors.brandBlue, t * 2)!
          : Color.lerp(AppColors.brandBlue, AppColors.brandCyan, (t - 0.5) * 2)!;

      paint.color = color;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - height, barWidth, height),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(SpectrumPainter old) => true;
}

class CirclePainter extends CustomPainter {
  CirclePainter({
    required this.animValue,
    required this.isPlaying,
    this.quality = VisualizerQuality.medium,
    this.innerRadius = 68.0,
    this.fftData = const <double>[],
  });

  final double animValue;
  final bool isPlaying;
  final VisualizerQuality quality;
  final double innerRadius;
  final List<double> fftData;

  static final _rng = math.Random(88);
  static final _seeds = List.generate(72, (i) => _rng.nextDouble());

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.40);
    final count = switch (quality) {
      VisualizerQuality.low => 36,
      VisualizerQuality.medium => 54,
      VisualizerQuality.high => 72,
    };

    final strokeW = math.max(2.2, (2 * math.pi * innerRadius) / (count * 1.7));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeW;

    final hasRealFft = isPlaying && fftData.isNotEmpty;

    for (int i = 0; i < count; i++) {
      final angle = (i / count) * 2 * math.pi;
      double spikeLength;

      if (hasRealFft) {
        final half = count / 2;
        final dist = ((i <= half ? i : count - i) / half);
        final fftIndex = (dist * (fftData.length - 1)).clamp(0, fftData.length - 1).round();
        final mag = fftData[fftIndex];
        spikeLength = 6.0 + (mag * 60.0).clamp(0.0, 65.0);
      } else {
        final seed = _seeds[i % _seeds.length];
        final harmonic1 = math.sin(animValue * math.pi * 2 * 2.3 + angle * 3);
        final harmonic2 =
            math.cos(animValue * math.pi * 2 * 1.5 + seed * math.pi * 2);
        final harmonic = ((harmonic1 * 0.6 + harmonic2 * 0.4) + 1.0) / 2.0;

        spikeLength = isPlaying
            ? (10.0 + harmonic * 46.0 * (0.35 + seed * 0.65))
            : 6.0;
      }

      final startR = innerRadius + 6.0;
      final endR = startR + spikeLength;

      final startX = center.dx + startR * math.cos(angle);
      final startY = center.dy + startR * math.sin(angle);
      final endX = center.dx + endR * math.cos(angle);
      final endY = center.dy + endR * math.sin(angle);

      final t = i / count;
      final color = t < 0.5
          ? Color.lerp(AppColors.brandPurple, AppColors.brandBlue, t * 2)!
          : Color.lerp(AppColors.brandBlue, AppColors.brandCyan, (t - 0.5) * 2)!;

      paint.color = color.withAlpha(240);
      canvas.drawLine(Offset(startX, startY), Offset(endX, endY), paint);
    }
  }

  @override
  bool shouldRepaint(CirclePainter old) => true;
}

class WavePainter extends CustomPainter {
  WavePainter({
    required this.animValue,
    required this.isPlaying,
    this.quality = VisualizerQuality.medium,
    this.fftData = const <double>[],
  });

  final double animValue;
  final bool isPlaying;
  final VisualizerQuality quality;
  final List<double> fftData;

  @override
  void paint(Canvas canvas, Size size) {
    final waveCount = switch (quality) {
      VisualizerQuality.low => 2,
      VisualizerQuality.medium => 3,
      VisualizerQuality.high => 4,
    };

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    final hasRealFft = isPlaying && fftData.isNotEmpty;
    final bassEnergy = hasRealFft
        ? (fftData.take(6).fold<double>(0.0, (a, b) => a + b) / 6.0)
        : 0.0;
    final highEnergy = hasRealFft
        ? (fftData.skip(16).fold<double>(0.0, (a, b) => a + b) / math.max(1, fftData.length - 16))
        : 0.0;

    final amplitude = isPlaying
        ? (size.height * 0.08 + bassEnergy * size.height * 0.28)
        : size.height * 0.02;
    final centerY = size.height * 0.40;

    for (int wave = 0; wave < waveCount; wave++) {
      final path = Path();
      final freq = 1.4 + wave * 0.6 + highEnergy * 2.5;
      final phase = animValue * math.pi * 2 + wave * 0.9;
      final a = amplitude * (1 - wave * 0.18);

      final step = quality == VisualizerQuality.low ? 3 : 1;
      path.moveTo(0, centerY);
      for (int x = 0; x <= size.width.toInt(); x += step) {
        final y = centerY +
            a * math.sin(freq * x / size.width * math.pi * 2 + phase);
        if (x == 0) {
          path.moveTo(x.toDouble(), y);
        } else {
          path.lineTo(x.toDouble(), y);
        }
      }

      final t = wave / math.max(1, waveCount - 1);
      final waveColor = Color.lerp(
        AppColors.brandPurple,
        AppColors.brandCyan,
        t,
      )!;

      paint.color = waveColor.withAlpha(220);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(WavePainter old) => true;
}

class ParticlesPainter extends CustomPainter {
  ParticlesPainter({
    required this.animValue,
    required this.isPlaying,
    this.quality = VisualizerQuality.medium,
    this.fftData = const <double>[],
  });

  final double animValue;
  final bool isPlaying;
  final VisualizerQuality quality;
  final List<double> fftData;

  static final _rng = math.Random(99);
  static final _particles = List.generate(
    100,
    (i) => [
      _rng.nextDouble(),
      _rng.nextDouble(),
      _rng.nextDouble(),
      _rng.nextDouble()
    ],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final t = animValue;

    final count = switch (quality) {
      VisualizerQuality.low => 35,
      VisualizerQuality.medium => 65,
      VisualizerQuality.high => 100,
    };

    final hasRealFft = isPlaying && fftData.isNotEmpty;
    final energy = hasRealFft
        ? (fftData.take(4).fold<double>(0.0, (a, b) => a + b) / 4.0)
        : 0.0;

    for (int i = 0; i < count; i++) {
      final p = _particles[i];
      final x = (p[0] + t * (0.08 + p[2] * 0.18 + energy * 0.25)) % 1.0 * size.width;
      final y =
          (p[1] + math.sin(t * math.pi * 2 + p[3] * 10) * 0.05) * size.height;
      final r = isPlaying ? (2.0 + p[2] * 4.0 + energy * 6.0) : 1.5;
      final alpha = isPlaying ? (0.4 + p[3] * 0.6) : 0.2;

      final color = Color.lerp(
        AppColors.brandPurple,
        AppColors.brandCyan,
        p[2],
      )!
          .withAlpha((alpha * 255).round());

      paint.color = color;
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }

  @override
  bool shouldRepaint(ParticlesPainter old) => true;
}

// ─── UI Helpers ───────────────────────────────────────────────────────────────

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    this.icon,
    this.customIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData? icon;
  final Widget? customIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;

    return SizedBox(
      width: 86,
      height: 74,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: selected
                ? accent.withAlpha(50)
                : Colors.black.withAlpha(90),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? accent
                  : Colors.white12,
              width: selected ? 1.5 : 0.5,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: accent.withAlpha(80),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (customIcon != null)
                customIcon!
              else if (icon != null)
                Icon(
                  icon,
                  size: 26,
                  color: selected
                      ? accent
                      : AppColors.textTertiaryDark,
                ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? Colors.white
                      : AppColors.textTertiaryDark,
                  fontSize: 11,
                  fontWeight: selected
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FanButtonIcon extends StatelessWidget {
  const _FanButtonIcon({required this.color, this.size = 24.0});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _FanIconPainter(color: color),
      ),
    );
  }
}

class _FanIconPainter extends CustomPainter {
  _FanIconPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Small center hub
    canvas.drawCircle(center, radius * 0.22, paint);

    // 3 aerodynamic curved turbine blades
    const numBlades = 3;
    final bladeLen = radius * 0.95;

    for (int i = 0; i < numBlades; i++) {
      final angle = i * (2 * math.pi / numBlades) - (math.pi / 2);
      final path = Path();

      final r1 = Offset(
        center.dx + radius * 0.22 * math.cos(angle - 0.4),
        center.dy + radius * 0.22 * math.sin(angle - 0.4),
      );
      final tip = Offset(
        center.dx + bladeLen * math.cos(angle + 0.38),
        center.dy + bladeLen * math.sin(angle + 0.38),
      );
      final ctrlLead = Offset(
        center.dx + bladeLen * 0.85 * math.cos(angle + 0.75),
        center.dy + bladeLen * 0.85 * math.sin(angle + 0.75),
      );
      final ctrlTrail = Offset(
        center.dx + bladeLen * 0.55 * math.cos(angle - 0.08),
        center.dy + bladeLen * 0.55 * math.sin(angle - 0.08),
      );
      final r2 = Offset(
        center.dx + radius * 0.22 * math.cos(angle + 0.35),
        center.dy + radius * 0.22 * math.sin(angle + 0.35),
      );

      path.moveTo(r1.dx, r1.dy);
      path.quadraticBezierTo(ctrlTrail.dx, ctrlTrail.dy, tip.dx, tip.dy);
      path.quadraticBezierTo(ctrlLead.dx, ctrlLead.dy, r2.dx, r2.dy);
      path.close();

      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FanIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _LiquidEnergyButtonIcon extends StatelessWidget {
  const _LiquidEnergyButtonIcon({required this.color, this.size = 26.0});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _LiquidEnergyIconPainter(color: color),
      ),
    );
  }
}

class _LiquidEnergyIconPainter extends CustomPainter {
  _LiquidEnergyIconPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    // Glowing organic liquid droplet in center
    final dropletPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final dropletPath = Path();
    dropletPath.moveTo(center.dx, center.dy - r * 0.65);
    dropletPath.cubicTo(
      center.dx + r * 0.42, center.dy - r * 0.1,
      center.dx + r * 0.42, center.dy + r * 0.45,
      center.dx, center.dy + r * 0.52,
    );
    dropletPath.cubicTo(
      center.dx - r * 0.42, center.dy + r * 0.45,
      center.dx - r * 0.42, center.dy - r * 0.1,
      center.dx, center.dy - r * 0.65,
    );
    dropletPath.close();
    canvas.drawPath(dropletPath, dropletPaint);

    // Swirling orbital liquid vortex energy arcs
    final ringPaint = Paint()
      ..color = color.withAlpha(180)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final arcRect = Rect.fromCircle(center: center, radius: r * 0.88);
    canvas.drawArc(arcRect, 0.4, 1.8, false, ringPaint);
    canvas.drawArc(arcRect, 3.5, 1.8, false, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidEnergyIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

// ─── Fan Visualizer Painter (Aerodynamic 4-Blade Turbine) ─────────────────────

class FanVisualizerPainter extends CustomPainter {
  FanVisualizerPainter({
    required this.rotationAngle,
    required this.currentVelocity,
    required this.isPlaying,
    required this.particles,
    required this.primaryColor,
    required this.secondaryColor,
    required this.particleSizeSetting,
    required this.tiltVector,
    required this.soundEnergy,
    required this.bassEnergy,
    this.quality = VisualizerQuality.medium,
    this.fftData = const <double>[],
    this.vibrationFactor = 0.0,
    this.vibrationPhase = 0.0,
    this.activeBlackHoles = const <ActiveBlackHole>[],
    this.gesturePoints = const <Offset>[],
  });

  final double rotationAngle;
  final double currentVelocity;
  final bool isPlaying;
  final List<LiquidParticle> particles;
  final Color primaryColor;
  final Color secondaryColor;
  final double particleSizeSetting;
  final Offset tiltVector;
  final double soundEnergy;
  final double bassEnergy;
  final VisualizerQuality quality;
  final List<double> fftData;
  final double vibrationFactor;
  final double vibrationPhase;
  final List<ActiveBlackHole> activeBlackHoles;
  final List<Offset> gesturePoints;

  @override
  void paint(Canvas canvas, Size size) {
    final baseCenter = Offset(size.width / 2, size.height * 0.40);
    // Mechanical shudder / vibration offset on fan touch (enhanced intensity)
    final vibOffset = vibrationFactor > 0.001
        ? Offset(
            math.sin(vibrationPhase) * 14.0 * vibrationFactor,
            math.cos(vibrationPhase * 1.4) * 9.0 * vibrationFactor,
          )
        : Offset.zero;
    final center = baseCenter + vibOffset;

    // Fan diameter occupies approximately 30–35% of visualization area width
    final fanDiameter = size.width * 0.32;
    final fanRadius = fanDiameter / 2.0;
    final hubRadius = fanRadius * 0.44;
    final currentRpm = (currentVelocity * 60.0 / (2 * math.pi)).abs();

    // ─── 1. Liquid Canvas Background Atmosphere ─────────────────────────────
    final tiltMag = tiltVector.distance.clamp(0.0, 1.5);
    if (tiltMag > 0.15) {
      final boundaryGlow = Paint()
        ..shader = RadialGradient(
          center: Alignment(
            (tiltVector.dx * 0.8).clamp(-1.0, 1.0),
            (tiltVector.dy * 0.8).clamp(-1.0, 1.0),
          ),
          radius: 1.2,
          colors: [
            primaryColor.withAlpha((22 * tiltMag).round().clamp(0, 45)),
            secondaryColor.withAlpha((18 * tiltMag).round().clamp(0, 35)),
            Colors.transparent,
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), boundaryGlow);
    }

    // ─── 2. Real-Time Interactive Glowing Touch / Circle Drawing Trail ───────
    if (gesturePoints.length >= 2) {
      final trailPath = Path()..moveTo(gesturePoints.first.dx, gesturePoints.first.dy);
      for (int i = 1; i < gesturePoints.length; i++) {
        trailPath.lineTo(gesturePoints[i].dx, gesturePoints[i].dy);
      }

      // Outer neon trail bloom
      final glowPaint = Paint()
        ..color = primaryColor.withAlpha(160)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawPath(trailPath, glowPaint);

      // Inner intense core stroke
      final corePaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(trailPath, corePaint);

      // Glowing touch bead at current leading fingertip
      final tip = gesturePoints.last;
      final tipGlow = Paint()
        ..color = Colors.white
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
      canvas.drawCircle(tip, 6.0, tipGlow);
      canvas.drawCircle(tip, 3.5, Paint()..color = Colors.white);
    }

    // ─── 3. Active Circle Black Holes in Fan Mode (Lasts 3s, collapses) ─────
    for (final bh in activeBlackHoles) {
      final bhCenter = bh.center;
      final rad = bh.currentRadius;
      if (rad <= 1.0) continue;

      // Accretion disk glow
      final bhAura = Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black,
            primaryColor.withAlpha(180),
            secondaryColor.withAlpha(130),
            Colors.transparent,
          ],
          stops: const [0.38, 0.65, 0.88, 1.0],
        ).createShader(Rect.fromCircle(center: bhCenter, radius: rad * 1.5));
      canvas.drawCircle(bhCenter, rad * 1.5, bhAura);

      // Relativistic rotating photon ring
      final photonRing = Paint()
        ..shader = SweepGradient(
          colors: [
            Colors.white,
            primaryColor,
            secondaryColor,
            Colors.white,
          ],
          transform: GradientRotation(rotationAngle * 3 + bh.age * 5),
        ).createShader(Rect.fromCircle(center: bhCenter, radius: rad * 0.72))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4;
      canvas.drawCircle(bhCenter, rad * 0.72, photonRing);

      // Singularity event horizon
      final horizonPaint = Paint()
        ..color = Colors.black
        ..style = PaintingStyle.fill;
      canvas.drawCircle(bhCenter, rad * 0.48, horizonPaint);

      // Concentrated shining star flare & cross spikes for small holes before bursting
      if (!bh.isBigHole && bh.shiningIntensity > 0.01) {
        final flareIntensity = bh.shiningIntensity.clamp(0.0, 1.0);
        final flareRad = rad * (1.2 + 1.8 * flareIntensity);
        final flarePaint = Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withAlpha((255 * flareIntensity).round()),
              const Color(0xFFFFE082).withAlpha((220 * flareIntensity).round()),
              primaryColor.withAlpha((140 * flareIntensity).round()),
              Colors.transparent,
            ],
            stops: const [0.0, 0.25, 0.6, 1.0],
          ).createShader(Rect.fromCircle(center: bhCenter, radius: flareRad));
        canvas.drawCircle(bhCenter, flareRad, flarePaint);

        // Cross diffraction spikes
        final spikeLen = flareRad * 1.6;
        final spikePaint = Paint()
          ..color = Colors.white.withAlpha((210 * flareIntensity).round())
          ..strokeWidth = 1.8 * flareIntensity
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(bhCenter.dx - spikeLen, bhCenter.dy),
          Offset(bhCenter.dx + spikeLen, bhCenter.dy),
          spikePaint,
        );
        canvas.drawLine(
          Offset(bhCenter.dx, bhCenter.dy - spikeLen),
          Offset(bhCenter.dx, bhCenter.dy + spikeLen),
          spikePaint,
        );
      }
    }

    // ─── 4. Micro-Particles Batch Drawing (Thousands of points at 120 FPS) ──
    final microPointsPrimary = <Offset>[];
    final microPointsSecondary = <Offset>[];
    final microPointsWhite = <Offset>[];
    final microPointsCyan = <Offset>[];

    final trailPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final dropletPaint = Paint()..isAntiAlias = true;

    final rScale = (0.7 + 0.6 * particleSizeSetting);

    for (int i = 0; i < particles.length; i++) {
      final p = particles[i];
      if (p.alpha <= 0.01) continue;
      final pPos = Offset(p.x, p.y);
      final rad = p.radius * rScale;

      if (p.isRainbow) {
        // Rainbow particle rendering
        dropletPaint
          ..color = p.color.withAlpha((p.alpha * 240).round().clamp(0, 255))
          ..maskFilter = null;
        canvas.drawCircle(pPos, rad * 1.2, dropletPaint);
      } else if (p.type == LiquidParticleType.ambient) {
        // Deep ambient glow points (no per-particle GPU blur shader for 60/120fps smoothness)
        dropletPaint
          ..color = p.color.withAlpha((p.alpha * 34).round().clamp(0, 255))
          ..maskFilter = null;
        canvas.drawCircle(pPos, rad * 2.1, dropletPaint);
      } else if (rad <= 2.2) {
        // High-density glitter points (grouped for batch GPU drawPoints)
        if (p.type == LiquidParticleType.energy) {
          microPointsWhite.add(pPos);
        } else if (i % 3 == 0) {
          microPointsCyan.add(pPos);
        } else if (i % 2 == 0) {
          microPointsPrimary.add(pPos);
        } else {
          microPointsSecondary.add(pPos);
        }
      } else {
        // Larger fluid droplets & energy bursts with velocity trails
        if (quality != VisualizerQuality.low && (p.vx.abs() > 8 || p.vy.abs() > 8)) {
          final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
          final trailLen = (speed * 0.045).clamp(3.0, 22.0);
          final trailAngle = math.atan2(p.vy, p.vx);
          final trailEnd = Offset(
            p.x - trailLen * math.cos(trailAngle),
            p.y - trailLen * math.sin(trailAngle),
          );

          trailPaint
            ..color = p.color.withAlpha((p.alpha * 65).round().clamp(0, 255))
            ..strokeWidth = rad * 1.1;
          canvas.drawLine(pPos, trailEnd, trailPaint);
        }

        // Soft outer fluid glow halo (alpha-blended without expensive per-particle blur)
        dropletPaint
          ..color = p.color.withAlpha(
              (p.alpha * (p.type == LiquidParticleType.energy ? 60 : 40)).round().clamp(0, 255))
          ..maskFilter = null;
        canvas.drawCircle(pPos, rad * (p.type == LiquidParticleType.energy ? 2.4 : 1.8), dropletPaint);

        // Core
        dropletPaint
          ..color = (p.type == LiquidParticleType.energy ? Colors.white : p.color)
              .withAlpha((p.alpha * 240).round().clamp(0, 255))
          ..maskFilter = null;
        canvas.drawCircle(pPos, rad, dropletPaint);
      }
    }

    // Batch draw the micro glitter particles
    final microStroke = (1.8 * particleSizeSetting).clamp(1.0, 3.5);
    if (microPointsPrimary.isNotEmpty) {
      final pPaint = Paint()
        ..color = primaryColor.withAlpha(190)
        ..strokeWidth = microStroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, microPointsPrimary, pPaint);
    }
    if (microPointsSecondary.isNotEmpty) {
      final sPaint = Paint()
        ..color = secondaryColor.withAlpha(190)
        ..strokeWidth = microStroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, microPointsSecondary, sPaint);
    }
    if (microPointsCyan.isNotEmpty) {
      final cPaint = Paint()
        ..color = const Color(0xFF00E5FF).withAlpha(200)
        ..strokeWidth = microStroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, microPointsCyan, cPaint);
    }
    if (microPointsWhite.isNotEmpty) {
      final wPaint = Paint()
        ..color = Colors.white.withAlpha(240)
        ..strokeWidth = (microStroke * 1.25).clamp(1.2, 4.2)
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, microPointsWhite, wPaint);
    }

    // ─── 5. Central Energy Turbine Fan (30–35% size) ─────────────────────────
    // A. Ambient core energy aura
    final coreAura = Paint()
      ..shader = RadialGradient(
        colors: [
          primaryColor.withAlpha((38 + 32 * soundEnergy).round().clamp(0, 255)),
          secondaryColor.withAlpha((28 + 28 * soundEnergy).round().clamp(0, 255)),
          Colors.transparent,
        ],
        stops: const [0.35, 0.70, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: fanRadius * 1.55));
    canvas.drawCircle(center, fanRadius * 1.55, coreAura);

    // B. Concentric thin orbital energy rings
    final orbitRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..isAntiAlias = true;

    for (int rIdx = 0; rIdx < 2; rIdx++) {
      final oRadius = fanRadius * (rIdx == 0 ? 1.08 : 0.88);
      final startAngle = rotationAngle * (rIdx == 0 ? 0.9 : -0.7) + (rIdx * 1.5);

      orbitRingPaint.shader = SweepGradient(
        startAngle: 0.0,
        endAngle: 2 * math.pi,
        colors: [
          primaryColor.withAlpha(0),
          primaryColor.withAlpha(90),
          secondaryColor.withAlpha(120),
          secondaryColor.withAlpha(0),
        ],
        transform: GradientRotation(startAngle),
      ).createShader(Rect.fromCircle(center: center, radius: oRadius));
      canvas.drawCircle(center, oRadius, orbitRingPaint);
    }

    // High-speed Turbine Aerodynamic Swept Disc Blur (6,000–8,000 RPM supersonic turbine blur)
    if (currentRpm > 1200) {
      final blurFactor = ((currentRpm - 1200) / 6800.0).clamp(0.0, 1.0);
      final discPaint = Paint()
        ..shader = SweepGradient(
          colors: [
            primaryColor.withAlpha((80 * blurFactor).round()),
            secondaryColor.withAlpha((90 * blurFactor).round()),
            primaryColor.withAlpha((80 * blurFactor).round()),
          ],
          transform: GradientRotation(rotationAngle * 2),
        ).createShader(Rect.fromCircle(center: center, radius: fanRadius))
        ..style = PaintingStyle.stroke
        ..strokeWidth = (fanRadius - hubRadius) * 0.94;
      canvas.drawCircle(center, (hubRadius + fanRadius) / 2, discPaint);
    }

    // C. Four Aerodynamic Curved Turbine Blades with Motion Blur
    void drawTurbineBlades(double angle, double opacityMult) {
      const numBlades = 4;
      for (int i = 0; i < numBlades; i++) {
        final baseAngle = angle + (i * math.pi / 2);
        final isPrimaryBlade = (i % 2 == 0);

        // Root chord on hub circle
        final rootStart = Offset(
          center.dx + hubRadius * math.cos(baseAngle - 0.24),
          center.dy + hubRadius * math.sin(baseAngle - 0.24),
        );
        final rootEnd = Offset(
          center.dx + hubRadius * math.cos(baseAngle + 0.16),
          center.dy + hubRadius * math.sin(baseAngle + 0.16),
        );

        // Swept backward aerodynamic blade tip at fanRadius (Clockwise orientation)
        final tipAngle = baseAngle - 0.52;
        final tip = Offset(
          center.dx + fanRadius * math.cos(tipAngle),
          center.dy + fanRadius * math.sin(tipAngle),
        );

        // Leading & trailing Bezier control points for smooth airfoil
        final leadCtrl1 = Offset(
          center.dx + (hubRadius + (fanRadius - hubRadius) * 0.40) * math.cos(baseAngle - 0.38),
          center.dy + (hubRadius + (fanRadius - hubRadius) * 0.40) * math.sin(baseAngle - 0.38),
        );
        final leadCtrl2 = Offset(
          center.dx + (hubRadius + (fanRadius - hubRadius) * 0.82) * math.cos(baseAngle - 0.62),
          center.dy + (hubRadius + (fanRadius - hubRadius) * 0.82) * math.sin(baseAngle - 0.62),
        );

        final trailCtrl1 = Offset(
          center.dx + (hubRadius + (fanRadius - hubRadius) * 0.70) * math.cos(baseAngle - 0.28),
          center.dy + (hubRadius + (fanRadius - hubRadius) * 0.70) * math.sin(baseAngle - 0.28),
        );
        final trailCtrl2 = Offset(
          center.dx + (hubRadius + (fanRadius - hubRadius) * 0.28) * math.cos(baseAngle + 0.10),
          center.dy + (hubRadius + (fanRadius - hubRadius) * 0.28) * math.sin(baseAngle + 0.10),
        );

        final bladePath = Path();
        bladePath.moveTo(rootStart.dx, rootStart.dy);
        bladePath.cubicTo(
          leadCtrl1.dx, leadCtrl1.dy,
          leadCtrl2.dx, leadCtrl2.dy,
          tip.dx, tip.dy,
        );
        bladePath.cubicTo(
          trailCtrl1.dx, trailCtrl1.dy,
          trailCtrl2.dx, trailCtrl2.dy,
          rootEnd.dx, rootEnd.dy,
        );
        bladePath.arcToPoint(
          rootStart,
          radius: Radius.circular(hubRadius),
          clockwise: false,
        );
        bladePath.close();

        final bladeColor1 = isPrimaryBlade ? primaryColor : secondaryColor;
        final bladeColor2 = isPrimaryBlade ? secondaryColor : primaryColor;

        // Translucent glass gradient
        final fillShader = LinearGradient(
          begin: Alignment(math.cos(tipAngle), math.sin(tipAngle)),
          end: Alignment(-math.cos(tipAngle), -math.sin(tipAngle)),
          colors: [
            bladeColor1.withAlpha(((180 + 60 * soundEnergy) * opacityMult).round().clamp(0, 255)),
            bladeColor2.withAlpha(((110 + 40 * soundEnergy) * opacityMult).round().clamp(0, 255)),
            bladeColor1.withAlpha((45 * opacityMult).round().clamp(0, 255)),
          ],
          stops: const [0.0, 0.65, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: fanRadius));

        final fillPaint = Paint()
          ..shader = fillShader
          ..style = PaintingStyle.fill;
        canvas.drawPath(bladePath, fillPaint);

        // Neon glow edge (blur)
        final glowPaint = Paint()
          ..color = bladeColor1.withAlpha(((140 + 100 * soundEnergy) * opacityMult).round().clamp(0, 255))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
        canvas.drawPath(bladePath, glowPaint);

        // Crisp luminous stroke
        final edgePaint = Paint()
          ..color = Colors.white.withAlpha((220 * opacityMult).round().clamp(0, 255))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        canvas.drawPath(bladePath, edgePaint);

        // Internal aerodynamic spine line
        final spinePath = Path();
        spinePath.moveTo(
          center.dx + hubRadius * math.cos(baseAngle + 0.05),
          center.dy + hubRadius * math.sin(baseAngle + 0.05),
        );
        spinePath.quadraticBezierTo(
          center.dx + (fanRadius * 0.65) * math.cos(baseAngle - 0.32),
          center.dy + (fanRadius * 0.65) * math.sin(baseAngle - 0.32),
          tip.dx, tip.dy,
        );
        final spinePaint = Paint()
          ..color = Colors.white.withAlpha(((150 + 80 * soundEnergy) * opacityMult).round().clamp(0, 255))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;
        canvas.drawPath(spinePath, spinePaint);
      }
    }

    // Motion blur swept trailing ghost passes (clock-wise trailing behind rotation)
    if (currentRpm > 900) {
      final ghostCount = currentRpm > 4500 ? 5 : (currentRpm > 2200 ? 3 : 2);
      const stepAngle = 0.065;
      for (int g = ghostCount; g >= 1; g--) {
        final ghostAngle = rotationAngle + (g * stepAngle);
        final ghostOpacity = 0.28 * (1.0 - (g - 1) / ghostCount);
        drawTurbineBlades(ghostAngle, ghostOpacity);
      }
    }

    // Main primary turbine blade pass
    drawTurbineBlades(rotationAngle, 1.0);

    // D. Central Hub Audio Equalizer Ring (64 radial tick marks)
    const numTicks = 64;
    final tickPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4;

    for (int k = 0; k < numTicks; k++) {
      final tickAngle = k * (2 * math.pi / numTicks) + (rotationAngle * 0.4);
      final isPrimaryTick = (k % 2 == 0);

      double tickMag = 0.0;
      if (fftData.isNotEmpty) {
        tickMag = fftData[k % fftData.length];
      } else {
        tickMag = 0.3 + 0.5 * math.sin((k * 0.35) + (rotationAngle * 3)).abs();
      }
      tickMag = tickMag.clamp(0.0, 1.0);

      final tickLength = 2.0 + (soundEnergy * 8.0 * tickMag);
      final tickStart = Offset(
        center.dx + (hubRadius + 1.0) * math.cos(tickAngle),
        center.dy + (hubRadius + 1.0) * math.sin(tickAngle),
      );
      final tickEnd = Offset(
        center.dx + (hubRadius + 1.0 + tickLength) * math.cos(tickAngle),
        center.dy + (hubRadius + 1.0 + tickLength) * math.sin(tickAngle),
      );

      final tickColor = isPrimaryTick ? primaryColor : secondaryColor;
      tickPaint.color = tickColor.withAlpha((160 + 95 * soundEnergy * tickMag).round().clamp(0, 255));
      canvas.drawLine(tickStart, tickEnd, tickPaint);
    }

    // E. Hub Circular Boundary Ring
    final hubBorderPaint = Paint()
      ..shader = SweepGradient(
        colors: [
          primaryColor,
          secondaryColor,
          primaryColor,
        ],
        transform: GradientRotation(rotationAngle),
      ).createShader(Rect.fromCircle(center: center, radius: hubRadius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, hubRadius, hubBorderPaint);

    // Inner dark backing disk
    final hubDiskPaint = Paint()
      ..color = const Color(0xFF0B0914)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, hubRadius - 0.5, hubDiskPaint);
  }

  @override
  bool shouldRepaint(covariant FanVisualizerPainter oldDelegate) => true;
}

// ─── Liquid Energy Field Painter (Cosmic Attractor & Fluid Vortex) ───────────

class LiquidEnergyFieldPainter extends CustomPainter {
  LiquidEnergyFieldPainter({
    required this.rotationAngle,
    required this.isPlaying,
    required this.particles,
    required this.primaryColor,
    required this.secondaryColor,
    required this.particleSizeSetting,
    required this.soundEnergy,
    required this.bassEnergy,
    this.quality = VisualizerQuality.medium,
    this.fftData = const <double>[],
    this.touchActive = false,
    this.touchPos = Offset.zero,
    this.centerHolePhase = CenterHolePhase.idle,
    this.centerBlackHoleTime = 0.0,
  });

  final double rotationAngle;
  final bool isPlaying;
  final List<LiquidParticle> particles;
  final Color primaryColor;
  final Color secondaryColor;
  final double particleSizeSetting;
  final double soundEnergy;
  final double bassEnergy;
  final VisualizerQuality quality;
  final List<double> fftData;
  final bool touchActive;
  final Offset touchPos;
  final CenterHolePhase centerHolePhase;
  final double centerBlackHoleTime;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.40);

    // ─── 1. Deep Cosmic Nebula Background Glow ───────────────────────────────
    final nebulaRadius = size.width * (0.65 + 0.25 * bassEnergy);
    final nebulaPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          primaryColor.withAlpha((40 + 40 * soundEnergy).round().clamp(0, 255)),
          secondaryColor.withAlpha((25 + 25 * bassEnergy).round().clamp(0, 255)),
          Colors.transparent,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: nebulaRadius));
    canvas.drawCircle(center, nebulaRadius, nebulaPaint);

    // ─── 2. Harmonic Fluid Expansion Ripples (Audio Beats) ───────────────────
    final ripplePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..isAntiAlias = true;

    for (int i = 0; i < 3; i++) {
      final phaseOffset = (rotationAngle * 0.6 + i * 2.1) % (2 * math.pi);
      final rProgress = phaseOffset / (2 * math.pi);
      final r = size.width * (0.15 + rProgress * 0.42);
      final alpha = ((1.0 - rProgress) * (70 + 80 * soundEnergy)).round().clamp(0, 255);

      ripplePaint.color = (i % 2 == 0 ? primaryColor : secondaryColor).withAlpha(alpha);
      canvas.drawCircle(center, r, ripplePaint);
    }

    // ─── 3. Interactive Touch Attractor (Reference Image 2) ──────────────────
    if (touchActive && touchPos != Offset.zero && centerHolePhase == CenterHolePhase.idle) {
      // Magnetic attractor singularity ring at touch position
      final touchHalo = Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withAlpha(220),
            primaryColor.withAlpha(160),
            secondaryColor.withAlpha(80),
            Colors.transparent,
          ],
          stops: const [0.0, 0.3, 0.7, 1.0],
        ).createShader(Rect.fromCircle(center: touchPos, radius: 48.0));
      canvas.drawCircle(touchPos, 48.0, touchHalo);

      final ringPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(touchPos, 14.0, ringPaint);
    }

    // ─── 4. Batch Drawing Micro-Particles (Reference Images 1 & 2) ───────────
    final microPointsPrimary = <Offset>[];
    final microPointsSecondary = <Offset>[];
    final microPointsWhite = <Offset>[];
    final microPointsCyan = <Offset>[];

    final trailPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final dropletPaint = Paint()..isAntiAlias = true;

    final rScale = (0.7 + 0.6 * particleSizeSetting);

    for (int i = 0; i < particles.length; i++) {
      final p = particles[i];
      if (p.alpha <= 0.01) continue;
      final pPos = Offset(p.x, p.y);
      final rad = p.radius * rScale;

      if (p.isRainbow) {
        // Rainbow particle rendering
        dropletPaint
          ..color = p.color.withAlpha((p.alpha * 240).round().clamp(0, 255))
          ..maskFilter = null;
        canvas.drawCircle(pPos, rad * 1.2, dropletPaint);
      } else if (p.type == LiquidParticleType.ambient) {
        dropletPaint
          ..color = p.color.withAlpha((p.alpha * 34).round().clamp(0, 255))
          ..maskFilter = null;
        canvas.drawCircle(pPos, rad * 2.2, dropletPaint);
      } else if (rad <= 2.2) {
        if (p.type == LiquidParticleType.energy) {
          microPointsWhite.add(pPos);
        } else if (i % 3 == 0) {
          microPointsCyan.add(pPos);
        } else if (i % 2 == 0) {
          microPointsPrimary.add(pPos);
        } else {
          microPointsSecondary.add(pPos);
        }
      } else {
        if (quality != VisualizerQuality.low && (p.vx.abs() > 8 || p.vy.abs() > 8)) {
          final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
          final trailLen = (speed * 0.045).clamp(3.0, 22.0);
          final trailAngle = math.atan2(p.vy, p.vx);
          final trailEnd = Offset(
            p.x - trailLen * math.cos(trailAngle),
            p.y - trailLen * math.sin(trailAngle),
          );

          trailPaint
            ..color = p.color.withAlpha((p.alpha * 70).round().clamp(0, 255))
            ..strokeWidth = rad * 1.1;
          canvas.drawLine(pPos, trailEnd, trailPaint);
        }

        dropletPaint
          ..color = p.color.withAlpha(
              (p.alpha * (p.type == LiquidParticleType.energy ? 60 : 40)).round().clamp(0, 255))
          ..maskFilter = null;
        canvas.drawCircle(pPos, rad * (p.type == LiquidParticleType.energy ? 2.4 : 1.8), dropletPaint);

        dropletPaint
          ..color = (p.type == LiquidParticleType.energy ? Colors.white : p.color)
              .withAlpha((p.alpha * 240).round().clamp(0, 255))
          ..maskFilter = null;
        canvas.drawCircle(pPos, rad, dropletPaint);
      }
    }

    final microStroke = (1.8 * particleSizeSetting).clamp(1.0, 3.5);
    if (microPointsPrimary.isNotEmpty) {
      final pPaint = Paint()
        ..color = primaryColor.withAlpha(190)
        ..strokeWidth = microStroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, microPointsPrimary, pPaint);
    }
    if (microPointsSecondary.isNotEmpty) {
      final sPaint = Paint()
        ..color = secondaryColor.withAlpha(190)
        ..strokeWidth = microStroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, microPointsSecondary, sPaint);
    }
    if (microPointsCyan.isNotEmpty) {
      final cPaint = Paint()
        ..color = const Color(0xFF00E5FF).withAlpha(200)
        ..strokeWidth = microStroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, microPointsCyan, cPaint);
    }
    if (microPointsWhite.isNotEmpty) {
      final wPaint = Paint()
        ..color = Colors.white.withAlpha(240)
        ..strokeWidth = (microStroke * 1.25).clamp(1.2, 4.2)
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, microPointsWhite, wPaint);
    }

    // ─── 5. Center Singularity Black Hole (On Holding Middle) ───────────────
    final isHoleActive = centerHolePhase == CenterHolePhase.swallowing ||
        centerHolePhase == CenterHolePhase.waitingEmpty;

    if (isHoleActive) {
      // Spinning Cosmic Void Accretion Disk
      final accretionDisc = Paint()
        ..shader = SweepGradient(
          colors: [
            primaryColor,
            secondaryColor,
            Colors.white,
            primaryColor,
          ],
          transform: GradientRotation(rotationAngle * 3.0 + centerBlackHoleTime * 6.0),
        ).createShader(Rect.fromCircle(center: center, radius: 80.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawCircle(center, 44.0, accretionDisc);

      // Blazing white/cyan photon ring
      final photonRing = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8;
      canvas.drawCircle(center, 30.0, photonRing);

      // Pitch black event horizon singularity core
      final singularityDisk = Paint()
        ..color = Colors.black
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, 26.0, singularityDisk);

      // Anticipation charging flare when all particles are swallowed and waiting for rainbow eruption
      if (centerHolePhase == CenterHolePhase.waitingEmpty) {
        final chargeFlare = Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white,
              const Color(0xFFFF0080).withAlpha(220),
              const Color(0xFF00F0FF).withAlpha(160),
              Colors.transparent,
            ],
            stops: const [0.0, 0.35, 0.70, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: 68.0));
        canvas.drawCircle(center, 68.0, chargeFlare);
      }
    } else {
      // Normal Central Liquid Energy Orb & Audio Core
      final coreRadius = 48.0 + (soundEnergy * 18.0);
      final coreGlow = Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withAlpha((180 + 75 * soundEnergy).round().clamp(0, 255)),
            primaryColor.withAlpha((120 + 80 * soundEnergy).round().clamp(0, 255)),
            secondaryColor.withAlpha((60 + 60 * soundEnergy).round().clamp(0, 255)),
            Colors.transparent,
          ],
          stops: const [0.0, 0.35, 0.70, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: coreRadius * 1.5));
      canvas.drawCircle(center, coreRadius * 1.5, coreGlow);

      // Audio Equalizer Ring around central core
      const numTicks = 48;
      final tickPaint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.6;

      for (int k = 0; k < numTicks; k++) {
        final tickAngle = k * (2 * math.pi / numTicks) + (rotationAngle * 0.3);
        double tickMag = 0.0;
        if (fftData.isNotEmpty) {
          tickMag = fftData[k % fftData.length];
        } else {
          tickMag = 0.3 + 0.5 * math.sin((k * 0.4) + (rotationAngle * 2)).abs();
        }
        tickMag = tickMag.clamp(0.0, 1.0);

        final tickLength = 2.0 + (soundEnergy * 10.0 * tickMag);
        final tickStart = Offset(
          center.dx + (coreRadius + 2.0) * math.cos(tickAngle),
          center.dy + (coreRadius + 2.0) * math.sin(tickAngle),
        );
        final tickEnd = Offset(
          center.dx + (coreRadius + 2.0 + tickLength) * math.cos(tickAngle),
          center.dy + (coreRadius + 2.0 + tickLength) * math.sin(tickAngle),
        );

        final tickColor = (k % 2 == 0) ? primaryColor : secondaryColor;
        tickPaint.color = tickColor.withAlpha((180 + 75 * tickMag).round().clamp(0, 255));
        canvas.drawLine(tickStart, tickEnd, tickPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant LiquidEnergyFieldPainter oldDelegate) => true;
}

// ─── Backwards Compatibility Aliases ─────────────────────────────────────────
typedef FanPainter = FanVisualizerPainter;
typedef LiquidEnergyPainter = FanVisualizerPainter;


