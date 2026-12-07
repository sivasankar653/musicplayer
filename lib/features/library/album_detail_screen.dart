import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/song_model.dart';
import '../../shared/widgets/artwork_widget.dart';
import '../../shared/widgets/song_tile.dart';
import '../player/player_provider.dart';
import 'library_provider.dart';

class AlbumDetailScreen extends ConsumerWidget {
  const AlbumDetailScreen({super.key, required this.albumId});
  final int albumId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albumsAsync = ref.watch(allAlbumsProvider);
    final songsAsync = ref.watch(albumSongsProvider(albumId));
    final currentSong = ref.watch(currentSongProvider);

    final album = albumsAsync.when(
      data: (albums) =>
          albums.where((a) => a.id == albumId).firstOrNull ??
          ApexAlbum(
              id: albumId, name: 'Album', artist: '', songCount: 0),
      loading: () => null,
      error: (_, _) => null,
    );

    return Scaffold(
      backgroundColor: AppColors.darkBg,
      body: songsAsync.when(
        data: (songs) => CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverAppBar(
              expandedHeight: 280,
              pinned: true,
              backgroundColor: AppColors.darkBg,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_ios_rounded,
                    color: AppColors.textPrimaryDark),
                onPressed: () => Navigator.pop(context),
              ),
              flexibleSpace: FlexibleSpaceBar(
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    ArtworkWidget(
                      id: albumId,
                      type: ArtworkType.ALBUM,
                      size: double.infinity,
                      fit: BoxFit.cover,
                    ),
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, AppColors.darkBg],
                        ),
                      ),
                    ),
                    if (album != null)
                      Positioned(
                        bottom: AppSpacing.xl,
                        left: AppSpacing.base,
                        right: AppSpacing.base,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              album.displayName,
                              style: const TextStyle(
                                color: AppColors.textPrimaryDark,
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${album.displayArtist} · ${songs.length} songs',
                              style: const TextStyle(
                                color: AppColors.textSecondaryDark,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded,
                      color: AppColors.textPrimaryDark),
                  color: const Color(0xFF1A1A2E),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'shuffle',
                        child: Text('Shuffle Play',
                            style: TextStyle(
                                color: AppColors.textPrimaryDark))),
                    PopupMenuItem(
                        value: 'queue',
                        child: Text('Add to Queue',
                            style: TextStyle(
                                color: AppColors.textPrimaryDark))),
                  ],
                  onSelected: (val) {
                    if (val == 'shuffle') {
                      final s = List<ApexSong>.from(songs)..shuffle();
                      ref.read(playerProvider.notifier).playSongs(s);
                    } else if (val == 'queue') {
                      for (final s in songs) {
                        ref.read(playerProvider.notifier).addToQueue(s);
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Added ${songs.length} songs to queue'),
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                ),
              ],
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.base, vertical: AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            ref.read(playerProvider.notifier).playSongs(songs),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play All'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brandPurple,
                          foregroundColor: Colors.white,
                          padding:
                              const EdgeInsets.symmetric(vertical: 12),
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
                          style:
                              TextStyle(color: AppColors.textPrimaryDark)),
                      style: OutlinedButton.styleFrom(
                        side:
                            const BorderSide(color: AppColors.darkBorder),
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.base, vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final song = songs[index];
                  return SongTile(
                    song: song,
                    showTrackNumber: true,
                    isPlaying: currentSong?.id == song.id,
                    onTap: () => ref
                        .read(playerProvider.notifier)
                        .playSongs(songs, startIndex: index),
                  );
                },
                childCount: songs.length,
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
        loading: () => const Center(
            child: CircularProgressIndicator(color: AppColors.brandPurple)),
        error: (e, _) => Center(
          child: Text('Error: $e',
              style: const TextStyle(color: AppColors.error)),
        ),
      ),
    );
  }
}
