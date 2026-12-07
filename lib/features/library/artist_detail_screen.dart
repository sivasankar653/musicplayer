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

class ArtistDetailScreen extends ConsumerWidget {
  const ArtistDetailScreen({super.key, required this.artistId});
  final int artistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artistsAsync = ref.watch(allArtistsProvider);
    final songsAsync = ref.watch(artistSongsProvider(artistId));
    final currentSong = ref.watch(currentSongProvider);

    final artist = artistsAsync.when(
      data: (artists) =>
          artists.where((a) => a.id == artistId).firstOrNull ??
          ApexArtist(
              id: artistId,
              name: 'Artist',
              songCount: 0,
              albumCount: 0),
      loading: () => null,
      error: (_, _) => null,
    );

    return Scaffold(
      backgroundColor: AppColors.darkBg,
      appBar: AppBar(
        backgroundColor: AppColors.darkBg,
        title: Text(
          artist?.displayName ?? 'Artist',
          style: const TextStyle(color: AppColors.textPrimaryDark),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded,
              color: AppColors.textPrimaryDark),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: songsAsync.when(
        data: (songs) => Column(
          children: [
            // Artist header
            Padding(
              padding: const EdgeInsets.all(AppSpacing.base),
              child: Row(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          AppColors.brandPurple.withAlpha(60),
                          AppColors.darkCard,
                        ],
                      ),
                    ),
                    child: ClipOval(
                      child: ArtworkWidget(
                        id: artistId,
                        type: ArtworkType.ARTIST,
                        size: 80,
                        borderRadius: 40,
                        placeholder: Icon(
                          Icons.person_rounded,
                          size: 36,
                          color: AppColors.brandPurple.withAlpha(150),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.base),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          artist?.displayName ?? '',
                          style: const TextStyle(
                            color: AppColors.textPrimaryDark,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${songs.length} songs · ${artist?.albumCount ?? 0} albums',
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
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.base),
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

            // Songs
            Expanded(
              child: ListView.builder(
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
                  );
                },
              ),
            ),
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
