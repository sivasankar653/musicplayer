import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/extensions/duration_ext.dart';
import '../../data/models/song_model.dart';
import 'artwork_widget.dart';

class SongTile extends ConsumerWidget {
  const SongTile({
    super.key,
    required this.song,
    this.isPlaying = false,
    this.showTrackNumber = false,
    this.trailing,
    this.onTap,
    this.onMoreTap,
  });

  final ApexSong song;
  final bool isPlaying;
  final bool showTrackNumber;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onMoreTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.only(
          left: 16,
          right: 4,
          top: 6,
          bottom: 6,
        ),
        child: Row(
          children: [
            // Artwork / track number
            if (showTrackNumber && song.trackNumber != null)
              SizedBox(
                width: 40,
                child: Text(
                  '${song.trackNumber}',
                  style: tt.bodySmall?.copyWith(
                    color: isPlaying
                        ? AppColors.brandPurple
                        : AppColors.textTertiaryDark,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              )
            else
              Stack(
                alignment: Alignment.center,
                children: [
                  ArtworkWidget(
                    id: song.albumId,
                    songId: song.id,
                    type: ArtworkType.ALBUM,
                    size: 52,
                    borderRadius: AppRadius.sm,
                  ),
                  if (isPlaying)
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: const Icon(
                        Icons.equalizer_rounded,
                        color: AppColors.brandPurple,
                        size: 22,
                      ),
                    ),
                ],
              ),

            const SizedBox(width: AppSpacing.md),

            // Title + artist
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    song.displayTitle,
                    style: tt.titleSmall?.copyWith(
                      color: isPlaying
                          ? AppColors.brandPurple
                          : AppColors.textPrimaryDark,
                      fontWeight:
                          isPlaying ? FontWeight.w600 : FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.displayArtist,
                    style: tt.bodySmall?.copyWith(
                      color: AppColors.textSecondaryDark,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            // Duration + more button
            Text(
              song.duration.toShortReadable(),
              style: tt.bodySmall?.copyWith(color: AppColors.textTertiaryDark),
            ),

            if (onMoreTap != null || trailing != null) ...[
              const SizedBox(width: AppSpacing.xs),
              trailing ??
                  IconButton(
                    icon: const Icon(Icons.more_vert, size: 20),
                    color: AppColors.textTertiaryDark,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: onMoreTap,
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
