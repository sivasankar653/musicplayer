import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'features/player/player_provider.dart';
import 'navigation/app_router.dart';
import 'shared/providers/theme_provider.dart';

class ApexApp extends ConsumerWidget {
  const ApexApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sessionRestorationProvider);
    final themeState = ref.watch(themeProvider);

    return MaterialApp.router(
      title: 'APEX Music Player',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(accent: themeState.accentColor),
      darkTheme: AppTheme.dark(accent: themeState.accentColor),
      themeMode: themeState.flutterThemeMode,
      routerConfig: appRouter,
    );
  }
}
