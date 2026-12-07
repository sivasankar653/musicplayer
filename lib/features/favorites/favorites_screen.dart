import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/song_model.dart';
import '../../shared/widgets/song_tile.dart';
import '../library/library_provider.dart';
import '../player/player_provider.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allSongsAsync = ref.watch(allSongsProvider);
    final favoritesAsync = ref.watch(favoritesProvider);
    final currentSong = ref.watch(currentSongProvider);

    final isLight = Theme.of(context).brightness == Brightness.light;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_rounded,
              color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Favorites',
          style: TextStyle(
            color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: allSongsAsync.when(
        data: (allSongs) {
          final favIds = favoritesAsync.value ?? {};
          final favSongs = allSongs.where((s) => favIds.contains(s.id)).toList();

          if (favSongs.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.darkCard,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.darkBorder),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Color(0xFFEC4899),
                      size: 44,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'No favorites yet',
                    style: TextStyle(
                      color: AppColors.textPrimaryDark,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Tap the heart icon on any song to save it here',
                    style: TextStyle(
                      color: AppColors.textSecondaryDark,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            );
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base, vertical: 12),
                  child: Row(
                    children: [
                      Text(
                        '${favSongs.length} ${favSongs.length == 1 ? 'song' : 'songs'}',
                        style: const TextStyle(
                          color: AppColors.textSecondaryDark,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      // Play all button
                      ElevatedButton.icon(
                        onPressed: () {
                          ref.read(playerProvider.notifier).playSongs(favSongs);
                        },
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        label: const Text('Play All'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brandPurple,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Shuffle button
                      IconButton(
                        icon: const Icon(Icons.shuffle_rounded, color: AppColors.textPrimaryDark),
                        onPressed: () {
                          final mutable = List<ApexSong>.from(favSongs)..shuffle();
                          ref.read(playerProvider.notifier).playSongs(mutable);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final song = favSongs[index];
                    return SongTile(
                      song: song,
                      isPlaying: currentSong?.id == song.id,
                      onTap: () {
                        ref.read(playerProvider.notifier).playSongs(favSongs, startIndex: index);
                      },
                    );
                  },
                  childCount: favSongs.length,
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 120),
              ),
            ],
          );
        },
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.brandPurple),
        ),
        error: (e, _) => Center(
          child: Text('Error loading songs: $e', style: const TextStyle(color: Colors.white)),
        ),
      ),
    );
  }
}
