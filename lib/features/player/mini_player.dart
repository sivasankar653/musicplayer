import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../player/player_provider.dart';
import '../player/mini_player_progress.dart';
import '../../shared/widgets/artwork_widget.dart';
import 'player_expanded_provider.dart';

class MiniPlayer extends ConsumerStatefulWidget {
  const MiniPlayer({
    super.key,
    this.onExpand,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.embedded = false,
  });

  final VoidCallback? onExpand;
  final ValueChanged<DragUpdateDetails>? onVerticalDragUpdate;
  final ValueChanged<DragEndDetails>? onVerticalDragEnd;
  final bool embedded;

  @override
  ConsumerState<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends ConsumerState<MiniPlayer> {
  double _dragDistance = 0.0;

  @override
  Widget build(BuildContext context) {
    final playbackAsync = ref.watch(playbackStateProvider);

    return playbackAsync.when(
      data: (playback) {
        final song = playback.song;
        if (song == null) return const SizedBox.shrink();

        final isPlaying = playback.isPlaying;

        final innerContent = Column(
          children: [
            // Progress bar at top edge
            const MiniPlayerProgress(),

            // Main row
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  children: [
                    // 1. Stationary Album Art on the left (never jumps or slides awkwardly)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: ArtworkWidget(
                        key: ValueKey(song.id),
                        id: song.albumId,
                        songId: song.id,
                        type: ArtworkType.ALBUM,
                        size: 44,
                        borderRadius: AppRadius.sm,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),

                    // 2. Song info with horizontal track swiping & smooth crossfade
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onExpand ??
                            () => ref.read(playerExpandedProvider.notifier).expand(),
                        onHorizontalDragUpdate: (details) {
                          _dragDistance += details.primaryDelta ?? 0;
                        },
                        onHorizontalDragEnd: (details) {
                          if (_dragDistance < -35) {
                            // Swipe left -> Next track
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).next();
                          } else if (_dragDistance > 35) {
                            // Swipe right -> Previous track
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).previous();
                          }
                          _dragDistance = 0.0;
                        },
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          layoutBuilder: (currentChild, previousChildren) {
                            return Stack(
                              alignment: Alignment.centerLeft,
                              children: <Widget>[
                                ...previousChildren,
                                ?currentChild,
                              ],
                            );
                          },
                          transitionBuilder: (child, animation) {
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0.08, 0.0),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                          child: SizedBox(
                            key: ValueKey(song.id),
                            width: double.infinity,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  song.displayTitle,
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
                                  song.displayArtist,
                                  style: const TextStyle(
                                    color: AppColors.textSecondaryDark,
                                    fontSize: 11,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 3. Playback Controls
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PlayPauseButton(isPlaying: isPlaying),
                        const SizedBox(width: 6),
                        _ControlButton(
                          icon: Icons.skip_next_rounded,
                          size: 28,
                          onTap: () {
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).next();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );

        if (widget.embedded) {
          return SizedBox(
            height: 68,
            child: innerContent,
          );
        }

        Widget content = Container(
          height: 68,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF141420),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.darkBorder, width: 0.5),
            boxShadow: [
              BoxShadow(
                color: AppColors.brandPurple.withAlpha(25),
                blurRadius: 16,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: innerContent,
          ),
        );

        if (!widget.embedded) {
          content = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onExpand ??
                () => ref.read(playerExpandedProvider.notifier).expand(),
            onVerticalDragUpdate: widget.onVerticalDragUpdate,
            onVerticalDragEnd: widget.onVerticalDragEnd,
            child: content,
          );
        }

        return content;
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _PlayPauseButton extends ConsumerWidget {
  const _PlayPauseButton({required this.isPlaying});
  final bool isPlaying;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = Theme.of(context).colorScheme.primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.lightImpact();
          final player = ref.read(playerProvider.notifier);
          if (isPlaying) {
            player.pause();
          } else {
            player.play();
          }
        },
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: accent.withAlpha(40),
            shape: BoxShape.circle,
            border: Border.all(
              color: accent.withAlpha(80),
              width: 1,
            ),
          ),
          child: Icon(
            isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            color: accent,
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.size,
    required this.onTap,
  });

  final IconData icon;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            icon,
            color: AppColors.textSecondaryDark,
            size: size,
          ),
        ),
      ),
    );
  }
}
