import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final audioEffectsServiceProvider = Provider<AudioEffectsService>((ref) {
  return AudioEffectsService();
});

/// Stream of real FFT magnitudes (0.0 - 1.0 per band) captured from playing audio
final realFftStreamProvider = StreamProvider.autoDispose<List<double>>((ref) {
  final service = ref.watch(audioEffectsServiceProvider);
  return service.fftStream;
});

class AudioEffectsService {
  static final AudioEffectsService _instance = AudioEffectsService._internal();
  factory AudioEffectsService() => _instance;
  AudioEffectsService._internal();

  static const _effectsChannel = MethodChannel('com.apex.musicplayer/audio_effects');
  static const _visualizerChannel = EventChannel('com.apex.musicplayer/visualizer_fft');

  int? _currentSessionId;
  int? get currentSessionId => _currentSessionId;
  double _volumeBoost = 0.0;
  Stream<List<double>>? _fftStream;

  Stream<List<double>> get fftStream {
    _fftStream ??= _visualizerChannel
        .receiveBroadcastStream()
        .map<List<double>>((dynamic event) {
          if (event is List) {
            return event.map((e) => (e as num).toDouble()).toList();
          }
          return const <double>[];
        })
        .handleError((dynamic e) {
          debugPrint('[AudioEffectsService] FFT stream error: $e');
          return const <double>[];
        });
    return _fftStream!;
  }

  Future<void> attachAudioSession(int sessionId) async {
    if (sessionId <= 0 || _currentSessionId == sessionId) return;
    _currentSessionId = sessionId;
    try {
      await _effectsChannel.invokeMethod('initEffects', {'sessionId': sessionId});
      if (_volumeBoost > 0) {
        await setVolumeBoost(_volumeBoost);
      }
      debugPrint('[AudioEffectsService] Initialized audio effects for session $sessionId');
    } catch (e) {
      debugPrint('[AudioEffectsService] initEffects failed: $e');
    }
  }

  Future<void> initVisualizer() async {
    try {
      await _effectsChannel.invokeMethod('initVisualizer');
    } catch (e) {
      debugPrint('[AudioEffectsService] initVisualizer failed: $e');
    }
  }

  Future<void> setEnabled(bool enabled) async {
    try {
      await _effectsChannel.invokeMethod('setEqualizerEnabled', {'enabled': enabled});
    } catch (e) {
      debugPrint('[AudioEffectsService] setEqualizerEnabled failed: $e');
    }
  }

  Future<void> setBandLevel(int band, int levelMillibels) async {
    try {
      await _effectsChannel.invokeMethod('setBandLevel', {
        'band': band,
        'level': levelMillibels,
      });
    } catch (e) {
      debugPrint('[AudioEffectsService] setBandLevel failed: $e');
    }
  }

  Future<void> setPreset(int presetIndex) async {
    try {
      await _effectsChannel.invokeMethod('setPreset', {'preset': presetIndex});
    } catch (e) {
      debugPrint('[AudioEffectsService] setPreset failed: $e');
    }
  }

  Future<void> setBassBoost(double strengthNormalized) async {
    try {
      final strength = (strengthNormalized.clamp(0.0, 1.0) * 1000).round();
      await _effectsChannel.invokeMethod('setBassBoost', {'strength': strength});
    } catch (e) {
      debugPrint('[AudioEffectsService] setBassBoost failed: $e');
    }
  }

  Future<void> setVirtualizer(double strengthNormalized) async {
    try {
      final strength = (strengthNormalized.clamp(0.0, 1.0) * 1000).round();
      await _effectsChannel.invokeMethod('setVirtualizer', {'strength': strength});
    } catch (e) {
      debugPrint('[AudioEffectsService] setVirtualizer failed: $e');
    }
  }

  /// Sets Android LoudnessEnhancer target gain (0.0..1.0 -> 0..+15 dB).
  Future<void> setVolumeBoost(double normalizedGain) async {
    _volumeBoost = normalizedGain.clamp(0.0, 1.0);
    try {
      final gainMb = (_volumeBoost * 1500).round();
      await _effectsChannel.invokeMethod('setLoudnessEnhancer', {'gainMb': gainMb});
    } catch (e) {
      debugPrint('[AudioEffectsService] setLoudnessEnhancer failed: $e');
    }
  }
}
