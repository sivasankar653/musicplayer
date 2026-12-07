import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/song_model.dart';
import '../../data/database/models/playlist_db_model.dart';
import '../../shared/providers/infrastructure_providers.dart';
import '../../shared/widgets/song_tile.dart';
import '../player/player_provider.dart';
import '../library/library_provider.dart';

class PlaylistDetailScreen extends ConsumerWidget {
  const PlaylistDetailScreen({super.key, required this.playlistId});
  final int playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistsAsync = ref.watch(allPlaylistsProvider);
    final songsAsync = ref.watch(playlistSongsProvider(playlistId));
    final currentSong = ref.watch(currentSongProvider);

    final playlist = playlistsAsync.when(
      data: (playlists) =>
          playlists.where((p) => p.id == playlistId).firstOrNull,
      loading: () => null,
      error: (_, _) => null,
    );

    return Scaffold(
      backgroundColor: AppColors.darkBg,
      appBar: AppBar(
        backgroundColor: AppColors.darkBg,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded,
              color: AppColors.textPrimaryDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          playlist?.name ?? 'Playlist',
          style: const TextStyle(color: AppColors.textPrimaryDark),
        ),
        actions: [
          if (playlist != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded,
                  color: AppColors.textPrimaryDark),
              color: const Color(0xFF1A1A2E),
              onSelected: (val) async {
                if (val == 'rename') {
                  await _renamePlaylist(context, ref, playlist);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'rename',
                  child: Text('Rename',
                      style: TextStyle(color: AppColors.textPrimaryDark)),
                ),
              ],
            ),
        ],
      ),
      body: songsAsync.when(
        data: (songs) => Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(AppSpacing.base),
              child: Row(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2A1060), Color(0xFF0F0820)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.queue_music_rounded,
                        color: AppColors.brandPurple, size: 36),
                  ),
                  const SizedBox(width: AppSpacing.base),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          playlist?.name ?? '',
                          style: const TextStyle(
                            color: AppColors.textPrimaryDark,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${songs.length} songs',
                          style: const TextStyle(
                            color: AppColors.textSecondaryDark,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Play buttons
            if (songs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.base),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => ref
                            .read(playerProvider.notifier)
                            .playSongs(songs),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play All'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brandPurple,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    OutlinedButton.icon(
                      onPressed: () {
                        final s = List<ApexSong>.from(songs)..shuffle();
                        ref.read(playerProvider.notifier).playSongs(s);
                      },
                      icon: const Icon(Icons.shuffle_rounded,
                          color: AppColors.textPrimaryDark),
                      label: const Text('Shuffle',
                          style: TextStyle(
                              color: AppColors.textPrimaryDark)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.darkBorder),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: AppSpacing.md),
            const Divider(color: AppColors.darkBorder, height: 1),

            // Songs list
            Expanded(
              child: songs.isEmpty
                  ? const Center(
                      child: Text('No songs in this playlist',
                          style: TextStyle(
                              color: AppColors.textSecondaryDark)),
                    )
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 120),
                      itemCount: songs.length,
                      itemBuilder: (context, index) {
                        final song = songs[index];
                        return SongTile(
                          song: song,
                          isPlaying: currentSong?.id == song.id,
                          onTap: () => ref
                              .read(playerProvider.notifier)
                              .playSongs(songs, startIndex: index),
                          onMoreTap: () =>
                              _showSongOptions(context, ref, song),
                        );
                      },
                    ),
            ),
          ],
        ),
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.brandPurple),
        ),
        error: (e, _) => Center(
          child: Text('Error: $e',
              style: const TextStyle(color: AppColors.error)),
        ),
      ),
    );
  }

  Future<void> _renamePlaylist(
      BuildContext context, WidgetRef ref, PlaylistDbModel playlist) async {
    final ctrl = TextEditingController(text: playlist.name);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Rename Playlist',
            style: TextStyle(color: AppColors.textPrimaryDark)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: AppColors.textPrimaryDark),
          cursorColor: AppColors.brandPurple,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          ),
          TextButton(
            onPressed: () async {
              if (ctrl.text.isNotEmpty) {
                await ref
                    .read(playlistDaoProvider)
                    .renamePlaylist(playlist.id, ctrl.text);
                ref.invalidate(allPlaylistsProvider);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('Save',
                style: TextStyle(color: AppColors.brandPurple)),
          ),
        ],
      ),
    );
  }

  void _showSongOptions(
      BuildContext context, WidgetRef ref, ApexSong song) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: const Color(0xFF141420),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.remove_circle_outline_rounded,
                color: AppColors.error),
            title: const Text('Remove from Playlist',
                style: TextStyle(color: AppColors.textPrimaryDark)),
            onTap: () async {
              await ref
                  .read(playlistDaoProvider)
                  .removeSongFromPlaylist(playlistId, song.id);
              ref.invalidate(playlistSongsProvider(playlistId));
              if (context.mounted) Navigator.pop(context);
            },
          ),
          if (ref.read(currentSongProvider)?.id != song.id)
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded,
                  color: AppColors.textSecondaryDark),
              title: const Text('Add to Queue',
                  style: TextStyle(color: AppColors.textPrimaryDark)),
              onTap: () {
                ref.read(playerProvider.notifier).addToQueue(song);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Added "${song.displayTitle}" to queue'),
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
