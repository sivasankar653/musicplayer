import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/song_model.dart';
import '../../library/widgets/song_metadata_editor_sheet.dart';
import '../models/lyrics_model.dart';
import '../providers/lyrics_state_provider.dart';

/// Modal bottom sheet allowing users to preview candidate lyrics, compare metadata,
/// and choose between applying lyrics only or integrating found metadata into their song details.
class LyricsCandidatePreviewSheet extends ConsumerWidget {
  const LyricsCandidatePreviewSheet({
    super.key,
    required this.song,
    required this.candidate,
  });

  final ApexSong song;
  final SongLyrics candidate;

  static Future<bool?> show(
    BuildContext context, {
    required ApexSong song,
    required SongLyrics candidate,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => LyricsCandidatePreviewSheet(
        song: song,
        candidate: candidate,
      ),
    );
  }

  void _applyLyrics(BuildContext context, WidgetRef ref) {
    ref.read(lyricsProvider.notifier).selectCandidate(candidate, song);
    Navigator.of(context).pop(true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Applied lyrics for "${candidate.title}"'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncTypeName = candidate.syncType == LyricsSyncType.word
        ? 'Word-by-word Karaoke'
        : candidate.syncType == LyricsSyncType.line
            ? 'Line-synchronized'
            : 'Plain Text';

    final badgeColor = candidate.syncType == LyricsSyncType.word
        ? AppColors.brandPink
        : candidate.syncType == LyricsSyncType.line
            ? AppColors.brandPurple
            : AppColors.textTertiaryDark;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF141420),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AppColors.darkBorder, width: 0.8)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            decoration: BoxDecoration(
              color: AppColors.textTertiaryDark.withAlpha(80),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 8),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: AppColors.textPrimaryDark, size: 20),
                  tooltip: 'Back to search results',
                  onPressed: () => Navigator.of(context).pop(false),
                ),
                const Text(
                  'Preview Lyrics',
                  style: TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeColor.withAlpha(30),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: badgeColor.withAlpha(80)),
                    ),
                    child: Text(
                      syncTypeName,
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.textSecondaryDark),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
          ),

          // Metadata Comparison Card
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 4),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.darkCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.darkBorder),
              ),
              child: Column(
                children: [
                  // Your Song Info
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(
                        width: 90,
                        child: Text(
                          'Your Song:',
                          style: TextStyle(color: AppColors.textTertiaryDark, fontSize: 12),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${song.displayTitle} • ${song.displayArtist}',
                          style: const TextStyle(
                            color: AppColors.textSecondaryDark,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: AppColors.darkBorder, height: 14),
                  // Found Online Info
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(
                        width: 90,
                        child: Text(
                          'Found Online:',
                          style: TextStyle(color: AppColors.brandPurple, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${candidate.title}${candidate.artist.isNotEmpty ? ' • ${candidate.artist}' : ''}${candidate.album.isNotEmpty ? ' (${candidate.album})' : ''}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 8),

          // Lyrics Preview Text Body
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF0C0C14),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.darkBorder.withAlpha(70)),
              ),
              child: candidate.lines.isNotEmpty
                  ? ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      itemCount: candidate.lines.length,
                      itemBuilder: (context, index) {
                        final line = candidate.lines[index];
                        final hasTime = candidate.syncType != LyricsSyncType.none;
                        final minutes = line.timestamp.inMinutes;
                        final seconds = line.timestamp.inSeconds % 60;
                        final timeStr =
                            '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (hasTime)
                                Container(
                                  width: 44,
                                  margin: const EdgeInsets.only(right: 10, top: 2),
                                  child: Text(
                                    timeStr,
                                    style: const TextStyle(
                                      color: AppColors.textTertiaryDark,
                                      fontSize: 11,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                              Expanded(
                                child: Text(
                                  line.text,
                                  style: TextStyle(
                                    color: Colors.white.withAlpha(220),
                                    fontSize: candidate.isTelugu ? 15 : 14,
                                    height: candidate.isTelugu ? 1.6 : 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Text(
                        candidate.plainLyrics.isNotEmpty
                            ? candidate.plainLyrics
                            : 'No lyric text available for preview.',
                        style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.6),
                      ),
                    ),
            ),
          ),

          // Action Buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 12, AppSpacing.lg, 24),
            child: Row(
              children: [
                // Secondary: Apply & Edit Metadata
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      ref.read(lyricsProvider.notifier).selectCandidate(candidate, song);
                      Navigator.of(context).pop(true);
                      SongMetadataEditorSheet.show(
                        context,
                        song,
                        suggestedTitle: candidate.title,
                        suggestedArtist: candidate.artist,
                        suggestedAlbum: candidate.album,
                      );
                    },
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text('Apply & Edit Info', style: TextStyle(fontSize: 12.5)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: AppColors.darkBorder),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Primary: Apply Lyrics Directly
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _applyLyrics(context, ref),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Apply Lyrics', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandPurple,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
