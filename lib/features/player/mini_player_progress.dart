import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../player/player_provider.dart';
import '../../core/theme/app_colors.dart';

class MiniPlayerProgress extends ConsumerWidget {
  const MiniPlayerProgress({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final position = ref.watch(positionProvider).when(
          data: (d) => d,
          loading: () => Duration.zero,
          error: (_, _) => Duration.zero,
        );

    final duration = ref.watch(playbackStateProvider).when(
          data: (s) => s.duration,
          loading: () => Duration.zero,
          error: (_, _) => Duration.zero,
        );

    final progress = duration.inMilliseconds > 0
        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final accent = Theme.of(context).colorScheme.primary;

    return Container(
      height: 2,
      color: AppColors.darkBorder,
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: progress,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                accent,
                accent.withAlpha(200),
                AppColors.brandCyan,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
