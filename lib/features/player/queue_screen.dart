import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/extensions/duration_ext.dart';
import '../../data/models/song_model.dart';
import '../../shared/widgets/artwork_widget.dart';
import 'player_provider.dart';

class QueueScreen extends ConsumerWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playbackAsync = ref.watch(playbackStateProvider);
    final tt = Theme.of(context).textTheme;

    return playbackAsync.when(
      data: (playback) {
        final queue = playback.queue;
        final currentIndex = playback.queueIndex;

        return Scaffold(
          backgroundColor: AppColors.darkBg,
          body: SafeArea(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.base,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            size: 32, color: AppColors.textPrimaryDark),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              'Play Queue',
                              style: tt.titleLarge?.copyWith(
                                color: AppColors.textPrimaryDark,
                              ),
                            ),
                            Text(
                              '${queue.length} tracks · ${_totalDuration(queue).toHoursMinutes()}',
                              style: tt.bodySmall?.copyWith(
                                color: AppColors.textSecondaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.shuffle_rounded,
                                color: AppColors.textSecondaryDark),
                            onPressed: () =>
                                ref.read(playerProvider.notifier).toggleShuffle(),
                          ),
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert_rounded,
                                color: AppColors.textSecondaryDark),
                            color: const Color(0xFF1A1A2E),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            onSelected: (value) {
                              if (value == 'clear') {
                                _confirmClear(context, ref);
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'clear',
                                child: Text('Clear Queue',
                                    style: TextStyle(
                                        color: AppColors.textPrimaryDark)),
                              ),
                              const PopupMenuItem(
                                value: 'save',
                                child: Text('Save as Playlist',
                                    style: TextStyle(
                                        color: AppColors.textPrimaryDark)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const Divider(
                    color: AppColors.darkBorder, thickness: 0.5, height: 0),

                // Queue list
                Expanded(
                  child: queue.isEmpty
                      ? const _EmptyQueue()
                      : ReorderableListView.builder(
                          padding: const EdgeInsets.only(bottom: 20),
                          itemCount: queue.length,
                          onReorderItem: (old, newIdx) => ref
                              .read(playerProvider.notifier)
                              .reorderQueue(old, newIdx),
                          buildDefaultDragHandles: false,
                          itemBuilder: (context, index) {
                            final song = queue[index];
                            final isCurrent = index == currentIndex;
                            return _QueueTile(
                              key: ValueKey('${song.id}_$index'),
                              song: song,
                              index: index,
                              isCurrent: isCurrent,
                              onTap: () => ref
                                  .read(playerProvider.notifier)
                                  .skipToQueueIndex(index),
                              onRemove: () => ref
                                  .read(playerProvider.notifier)
                                  .removeFromQueue(index),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const Scaffold(
        backgroundColor: AppColors.darkBg,
        body: Center(
            child: CircularProgressIndicator(color: AppColors.brandPurple)),
      ),
      error: (_, _) => const Scaffold(
        backgroundColor: AppColors.darkBg,
        body: _EmptyQueue(),
      ),
    );
  }

  Duration _totalDuration(List<ApexSong> songs) =>
      songs.fold(Duration.zero, (t, s) => t + s.duration);

  void _confirmClear(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Clear Queue',
            style: TextStyle(color: AppColors.textPrimaryDark)),
        content: const Text('Remove all songs from the queue?',
            style: TextStyle(color: AppColors.textSecondaryDark)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          ),
          TextButton(
            onPressed: () {
              ref.read(playerProvider.notifier).clearQueue();
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('Clear',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({
    super.key,
    required this.song,
    required this.index,
    required this.isCurrent,
    required this.onTap,
    required this.onRemove,
  });

  final ApexSong song;
  final int index;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 8),
      tileColor: isCurrent ? AppColors.brandPurple.withAlpha(20) : null,
      leading: Stack(
        alignment: Alignment.center,
        children: [
          ArtworkWidget(
            id: song.albumId,
            type: ArtworkType.ALBUM,
            size: 46,
            borderRadius: 8,
          ),
          if (isCurrent)
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.equalizer_rounded,
                  color: AppColors.brandPurple, size: 18),
            ),
        ],
      ),
      title: Text(
        song.displayTitle,
        style: TextStyle(
          color:
              isCurrent ? AppColors.brandPurple : AppColors.textPrimaryDark,
          fontSize: 14,
          fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        song.displayArtist,
        style: const TextStyle(
            color: AppColors.textSecondaryDark, fontSize: 12),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            song.duration.toShortReadable(),
            style:
                const TextStyle(color: AppColors.textTertiaryDark, fontSize: 12),
          ),
          const SizedBox(width: 4),
          ReorderableDragStartListener(
            index: index,
            child: const Icon(Icons.drag_handle_rounded,
                color: AppColors.textTertiaryDark, size: 22),
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.queue_music_rounded,
              size: 64, color: AppColors.darkBorder),
          SizedBox(height: 16),
          Text('Queue is empty',
              style:
                  TextStyle(color: AppColors.textSecondaryDark, fontSize: 16)),
        ],
      ),
    );
  }
}
