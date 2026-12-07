import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/song_model.dart';
import '../../shared/widgets/artwork_widget.dart';
import '../player/player_provider.dart';
import '../player/player_expanded_provider.dart';
import '../library/library_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allSongs = ref.watch(allSongsProvider);
    final currentSong = ref.watch(currentSongProvider);
    final recentSongsAsync = ref.watch(recentlyPlayedSongsProvider);
    final mostPlayedAsync = ref.watch(mostPlayedSongsProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            floating: true,
            backgroundColor: Colors.transparent,
            toolbarHeight: 64,
            flexibleSpace: _HomeAppBar(greeting: _greeting()),
          ),

          SliverPadding(
            padding: const EdgeInsets.only(bottom: 24),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                if (currentSong != null) ...[
                  _NowPlayingCard(song: currentSong),
                  const SizedBox(height: AppSpacing.base),
                ],
                allSongs.when(
                  data: (songs) => songs.isEmpty
                      ? const _EmptyLibraryState()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Section(
                              title: 'Recently Played',
                              onSeeAll: () => context.go('/library?tab=songs&sort=recent'),
                              child: recentSongsAsync.when(
                                data: (recents) => _HorizontalAlbumList(
                                  songs: recents.isNotEmpty
                                      ? recents
                                      : songs.take(10).toList(),
                                ),
                                loading: () => _HorizontalAlbumList(
                                  songs: songs.take(10).toList(),
                                ),
                                error: (_, _) => _HorizontalAlbumList(
                                  songs: songs.take(10).toList(),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.base),
                            _Section(
                              title: 'Most Played',
                              onSeeAll: () => context.go('/library?tab=songs&sort=most_played'),
                              child: mostPlayedAsync.when(
                                data: (items) => _MostPlayedList(items: items),
                                loading: () => const SizedBox.shrink(),
                                error: (_, _) => const SizedBox.shrink(),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.base),
                            const _MadeForYouSection(),
                            const SizedBox(height: AppSpacing.base),
                            _Section(
                              title: 'Quick Access',
                              child: const _QuickAccessRow(),
                            ),
                            const SizedBox(height: AppSpacing.base),
                          ],
                        ),
                  loading: () => const _LoadingState(),
                  error: (e, _) => _PermissionState(
                    onRetry: () => ref.invalidate(allSongsProvider),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeAppBar extends StatelessWidget {
  const _HomeAppBar({required this.greeting});
  final String greeting;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.base, vertical: AppSpacing.md),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.darkCard,
            child: Icon(Icons.person_rounded,
                size: 20, color: AppColors.textSecondaryDark),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  greeting,
                  style: const TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Let the music take you higher',
                  style: TextStyle(
                    color: AppColors.textSecondaryDark,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.search_rounded,
                color: AppColors.textPrimaryDark, size: 26),
            onPressed: () => GoRouter.of(context).go('/search'),
          ),
          IconButton(
            icon: const Icon(Icons.settings_rounded,
                color: AppColors.textTertiaryDark, size: 22),
            onPressed: () => GoRouter.of(context).push('/settings'),
          ),
        ],
      ),
    );
  }
}

class _NowPlayingCard extends ConsumerWidget {
  const _NowPlayingCard({required this.song});
  final ApexSong song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPlaying = ref.watch(isPlayingProvider);
    final accent = Theme.of(context).colorScheme.primary;

    return GestureDetector(
      onTap: () => ref.read(playerExpandedProvider.notifier).expand(),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withAlpha(40),
              AppColors.darkCard,
            ],
          ),
          borderRadius: BorderRadius.circular(AppRadius.card),
          border:
              Border.all(color: accent.withAlpha(60), width: 0.5),
        ),
        child: Row(
          children: [
            ArtworkWidget(
              id: song.albumId,
              songId: song.id,
              type: ArtworkType.ALBUM,
              size: 52,
              borderRadius: AppRadius.sm,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Now Playing',
                    style: TextStyle(
                      color: accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1,
                    ),
                  ),
                  Text(
                    song.displayTitle,
                    style: const TextStyle(
                      color: AppColors.textPrimaryDark,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    song.displayArtist,
                    style: const TextStyle(
                      color: AppColors.textSecondaryDark,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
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
                  color: accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: accent.withAlpha(80),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HorizontalAlbumList extends ConsumerWidget {
  const _HorizontalAlbumList({required this.songs});
  final List<ApexSong> songs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
        itemCount: songs.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (context, index) {
          final song = songs[index];
          return GestureDetector(
            onTap: () =>
                ref.read(playerProvider.notifier).playSongs(songs, startIndex: index),
            child: SizedBox(
              width: 100,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ArtworkWidget(
                      id: song.albumId,
                      songId: song.id,
                      type: ArtworkType.ALBUM,
                      size: 100,
                      borderRadius: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    song.displayTitle,
                    style: const TextStyle(
                      color: AppColors.textPrimaryDark,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    song.displayArtist,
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
          );
        },
      ),
    );
  }
}

class _MostPlayedList extends ConsumerWidget {
  const _MostPlayedList({required this.items});
  final List<({ApexSong song, int playCount})> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = Theme.of(context).colorScheme.primary;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base, vertical: AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.darkCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.darkBorder),
          ),
          child: const Text(
            'Play songs to see your most played tracks here',
            style: TextStyle(color: AppColors.textSecondaryDark, fontSize: 13),
          ),
        ),
      );
    }

    final topItems = items.take(5).toList();
    final queueSongs = topItems.map((e) => e.song).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
      child: Column(
        children: [
          for (int i = 0; i < topItems.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i < topItems.length - 1 ? 8 : 0),
              child: Material(
                color: AppColors.darkCard,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => ref
                      .read(playerProvider.notifier)
                      .playSongs(queueSongs, startIndex: i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.darkBorder),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: ArtworkWidget(
                            id: topItems[i].song.albumId,
                            songId: topItems[i].song.id,
                            type: ArtworkType.ALBUM,
                            size: 46,
                            borderRadius: 10,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                topItems[i].song.displayTitle,
                                style: const TextStyle(
                                  color: AppColors.textPrimaryDark,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                topItems[i].song.displayArtist,
                                style: const TextStyle(
                                  color: AppColors.textSecondaryDark,
                                  fontSize: 12,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: accent.withAlpha(30),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: accent.withAlpha(90)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.play_arrow_rounded, size: 15, color: accent),
                              const SizedBox(width: 2),
                              Text(
                                '${topItems[i].playCount}',
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MadeForYouSection extends StatelessWidget {
  const _MadeForYouSection();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Made for You',
            style: TextStyle(
              color: AppColors.textPrimaryDark,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              _MadeForYouCard(
                icon: Icons.favorite_rounded,
                label: 'Favorites',
                color: const Color(0xFFEC4899),
                gradient: const LinearGradient(
                  colors: [Color(0xFF4A0020), Color(0xFF1A0010)],
                ),
                onTap: () => context.push('/favorites'),
              ),
              const SizedBox(width: AppSpacing.md),
              _MadeForYouCard(
                icon: Icons.library_add_rounded,
                label: 'Recently\nAdded',
                color: Theme.of(context).colorScheme.primary,
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary.withAlpha(50),
                    const Color(0xFF0F0820),
                  ],
                ),
                onTap: () => context.go('/library?tab=songs&sort=recent'),
              ),
              const SizedBox(width: AppSpacing.md),
              _MadeForYouCard(
                icon: Icons.replay_rounded,
                label: 'Rediscover',
                color: AppColors.brandCyan,
                gradient: const LinearGradient(
                  colors: [Color(0xFF003040), Color(0xFF001015)],
                ),
                onTap: () => context.go('/library?tab=songs'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MadeForYouCard extends StatelessWidget {
  const _MadeForYouCard({
    required this.icon,
    required this.label,
    required this.color,
    required this.gradient,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final LinearGradient gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 90,
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: color.withAlpha(60), width: 0.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAccessRow extends StatelessWidget {
  const _QuickAccessRow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _QuickItem(
            icon: Icons.music_note_rounded,
            label: 'All Songs',
            onTap: () => context.go('/library?tab=songs'),
          ),
          _QuickItem(
            icon: Icons.album_rounded,
            label: 'Albums',
            onTap: () => context.go('/library?tab=albums'),
          ),
          _QuickItem(
            icon: Icons.person_rounded,
            label: 'Artists',
            onTap: () => context.go('/library?tab=artists'),
          ),
          _QuickItem(
            icon: Icons.queue_music_rounded,
            label: 'Playlists',
            onTap: () => context.go('/playlists'),
          ),
        ],
      ),
    );
  }
}

class _QuickItem extends StatelessWidget {
  const _QuickItem({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: AppColors.darkCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.darkBorder, width: 0.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: AppColors.textSecondaryDark),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondaryDark,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.onSeeAll});
  final String title;
  final Widget child;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.textPrimaryDark,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (onSeeAll != null)
                GestureDetector(
                  onTap: onSeeAll,
                  child: Text(
                    'See All',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        child,
      ],
    );
  }
}

class _EmptyLibraryState extends StatelessWidget {
  const _EmptyLibraryState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(AppSpacing.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.music_off_rounded, size: 80, color: AppColors.darkBorder),
            SizedBox(height: AppSpacing.base),
            Text(
              'No Music Found',
              style: TextStyle(
                color: AppColors.textPrimaryDark,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: AppSpacing.sm),
            Text(
              'Add audio files to your device to start listening.',
              style: TextStyle(
                color: AppColors.textSecondaryDark,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
                color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: AppSpacing.base),
            const Text('Scanning library...',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          ],
        ),
      ),
    );
  }
}

class _PermissionState extends StatelessWidget {
  const _PermissionState({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.folder_off_rounded,
                size: 80, color: AppColors.darkBorder),
            const SizedBox(height: AppSpacing.base),
            const Text(
              'Permission Required',
              style: TextStyle(
                color: AppColors.textPrimaryDark,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'APEX needs access to your audio files to display your library.',
              style: TextStyle(color: AppColors.textSecondaryDark, fontSize: 14),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xxl, vertical: AppSpacing.md),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Grant Permission'),
            ),
          ],
        ),
      ),
    );
  }
}


