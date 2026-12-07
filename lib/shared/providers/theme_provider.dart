import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../providers/infrastructure_providers.dart';

enum AppThemeMode { dark, light, system }

class ThemeState {
  const ThemeState({
    required this.mode,
    required this.accentColor,
    required this.animationsEnabled,
  });

  final AppThemeMode mode;
  final Color accentColor;
  final bool animationsEnabled;

  ThemeMode get flutterThemeMode => switch (mode) {
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.system => ThemeMode.system,
  };

  static const defaultState = ThemeState(
    mode: AppThemeMode.dark,
    accentColor: Color(0xFF7B5CF0),
    animationsEnabled: true,
  );
}

class ThemeNotifier extends Notifier<ThemeState> {
  @override
  ThemeState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final modeInt = prefs.getInt(AppConstants.keyThemeMode) ?? 0;
    final colorValue = prefs.getInt(AppConstants.keyAccentColorValue) ?? 0xFF7B5CF0;
    final animations = prefs.getBool(AppConstants.keyAnimationsEnabled) ?? true;

    return ThemeState(
      mode: AppThemeMode.values[modeInt.clamp(0, AppThemeMode.values.length - 1)],
      accentColor: Color(colorValue),
      animationsEnabled: animations,
    );
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setInt(AppConstants.keyThemeMode, mode.index);
    state = ThemeState(
      mode: mode,
      accentColor: state.accentColor,
      animationsEnabled: state.animationsEnabled,
    );
  }

  Future<void> setAccentColor(Color color) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setInt(AppConstants.keyAccentColorValue, color.toARGB32());
    state = ThemeState(
      mode: state.mode,
      accentColor: color,
      animationsEnabled: state.animationsEnabled,
    );
  }

  Future<void> setAnimationsEnabled(bool enabled) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(AppConstants.keyAnimationsEnabled, enabled);
    state = ThemeState(
      mode: state.mode,
      accentColor: state.accentColor,
      animationsEnabled: enabled,
    );
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeState>(ThemeNotifier.new);
