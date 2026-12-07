import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path/path.dart' as p;
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/song_model.dart';
import '../../../shared/widgets/artwork_widget.dart';
import 'song_metadata_editor_sheet.dart';

/// File info and technical audio inspection modal.
/// Includes 1-touch copy for file name, paths, and metadata tags with haptic feedback.
class SongInfoSheet extends StatelessWidget {
  const SongInfoSheet({super.key, required this.song});

  final ApexSong song;

  static Future<void> show(BuildContext context, ApexSong song) {
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SongInfoSheet(song: song),
    );
  }

  void _copyToClipboard(BuildContext context, String label, String value) {
    if (value.trim().isEmpty) return;
    Clipboard.setData(ClipboardData(text: value));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text('Copied $label to clipboard')),
          ],
        ),
        duration: const Duration(milliseconds: 1800),
        backgroundColor: const Color(0xFF6366F1),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  String _formatFileSize(int? bytes) {
    if (bytes == null || bytes <= 0) return 'Unknown size';
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    } else if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }

  String _estimateBitrate(int? sizeBytes, Duration duration) {
    if (sizeBytes == null || sizeBytes <= 0 || duration.inSeconds <= 0) {
      return 'Standard Bitrate';
    }
    final kbps = ((sizeBytes * 8) / (duration.inSeconds * 1000)).round();
    if (kbps >= 300) return '320 kbps (HQ)';
    if (kbps >= 240) return '256 kbps (VBR)';
    if (kbps >= 180) return '192 kbps (Standard)';
    if (kbps >= 120) return '128 kbps';
    return '$kbps kbps';
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String _formatDateTime(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final m = months[dt.month - 1];
    final d = dt.day.toString().padLeft(2, '0');
    final y = dt.year;
    final hour12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$m $d, $y • $hour12:$minute $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final fileName = song.path.isNotEmpty ? p.basename(song.path) : song.displayTitle;
    final fileDir = song.path.isNotEmpty ? p.dirname(song.path) : 'Internal Storage';
    final extension = song.path.isNotEmpty
        ? p.extension(song.path).replaceAll('.', '').toUpperCase()
        : 'MP3';

    int? actualSize = song.size;
    DateTime? lastModified;
    if (song.path.isNotEmpty) {
      try {
        final f = File(song.path);
        if (f.existsSync()) {
          actualSize ??= f.lengthSync();
          lastModified = f.lastModifiedSync();
        }
      } catch (_) {}
    }

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF0F0F18),
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        border: Border(top: BorderSide(color: Color(0xFF262638), width: 1)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            width: 42,
            height: 4.5,
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(50),
              borderRadius: BorderRadius.circular(3),
            ),
          ),

          // Top action bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Track & File Details',
                  style: TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_note_rounded, color: AppColors.brandPurple, size: 24),
                      tooltip: 'Edit Song Info',
                      onPressed: () {
                        Navigator.of(context).pop();
                        SongMetadataEditorSheet.show(context, song);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: AppColors.textTertiaryDark, size: 22),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const Divider(color: Color(0xFF1E1E2E), height: 1),

          // Main scrollable content
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 14),
              children: [
                // Hero Banner: Artwork, Title & Artist
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF171726),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF2A2A40), width: 0.8),
                  ),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.brandPurple.withAlpha(60),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: ArtworkWidget(
                            id: song.albumId,
                            type: ArtworkType.ALBUM,
                            size: 68,
                            borderRadius: 14,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song.displayTitle,
                              style: const TextStyle(
                                color: AppColors.textPrimaryDark,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              song.displayArtist,
                              style: const TextStyle(
                                color: AppColors.brandPurple,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              song.displayAlbum,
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
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // CARD 1: File Identity (File Name & Path)
                _CardContainer(
                  title: 'FILE INFORMATION',
                  child: Column(
                    children: [
                      // File Name Tile
                      _MetadataCopyRow(
                        icon: Icons.insert_drive_file_rounded,
                        label: 'File Name',
                        value: fileName,
                        badge: extension,
                        onTap: () => _copyToClipboard(context, 'File Name', fileName),
                      ),
                      const Divider(color: Color(0xFF242436), height: 1),
                      // Path Tile
                      _MetadataCopyRow(
                        icon: Icons.folder_open_rounded,
                        label: 'File Location',
                        value: song.path.isNotEmpty ? song.path : fileDir,
                        isPath: true,
                        onTap: () => _copyToClipboard(context, 'File Path', song.path.isNotEmpty ? song.path : fileDir),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // CARD 2: Technical Audio Specs 2x2 Grid
                _CardContainer(
                  title: 'AUDIO TECHNICAL SPECIFICATIONS',
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            _MetricItem(
                              icon: Icons.audiotrack_rounded,
                              label: 'Format',
                              value: extension,
                              color: const Color(0xFF38BDF8),
                            ),
                            const SizedBox(height: 12),
                            _MetricItem(
                              icon: Icons.speed_rounded,
                              label: 'Estimated Bitrate',
                              value: _estimateBitrate(actualSize, song.duration),
                              color: const Color(0xFFA855F7),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            _MetricItem(
                              icon: Icons.data_usage_rounded,
                              label: 'File Size',
                              value: _formatFileSize(actualSize),
                              color: const Color(0xFF34D399),
                            ),
                            const SizedBox(height: 12),
                            _MetricItem(
                              icon: Icons.timer_rounded,
                              label: 'Duration',
                              value: _formatDuration(song.duration),
                              color: const Color(0xFFF472B6),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // CARD 3: Metadata Tags
                _CardContainer(
                  title: 'METADATA TAGS',
                  child: Column(
                    children: [
                      _MetadataCopyRow(
                        icon: Icons.title_rounded,
                        label: 'Title Tag',
                        value: song.title.isNotEmpty ? song.title : 'None',
                        onTap: () => _copyToClipboard(context, 'Title Tag', song.title),
                      ),
                      const Divider(color: Color(0xFF242436), height: 1),
                      _MetadataCopyRow(
                        icon: Icons.person_rounded,
                        label: 'Artist Tag',
                        value: song.displayArtist,
                        onTap: () => _copyToClipboard(context, 'Artist Tag', song.displayArtist),
                      ),
                      const Divider(color: Color(0xFF242436), height: 1),
                      _MetadataCopyRow(
                        icon: Icons.album_rounded,
                        label: 'Album Tag',
                        value: song.displayAlbum,
                        onTap: () => _copyToClipboard(context, 'Album Tag', song.displayAlbum),
                      ),
                      if (song.genre != null && song.genre!.isNotEmpty) ...[
                        const Divider(color: Color(0xFF242436), height: 1),
                        _MetadataCopyRow(
                          icon: Icons.category_rounded,
                          label: 'Genre',
                          value: song.genre!,
                          onTap: () => _copyToClipboard(context, 'Genre', song.genre!),
                        ),
                      ],
                      if (song.trackNumber != null && song.trackNumber! > 0) ...[
                        const Divider(color: Color(0xFF242436), height: 1),
                        _MetadataCopyRow(
                          icon: Icons.format_list_numbered_rounded,
                          label: 'Track Number',
                          value: '${song.trackNumber}',
                        ),
                      ],
                      const Divider(color: Color(0xFF242436), height: 1),
                      _MetadataCopyRow(
                        icon: Icons.calendar_today_rounded,
                        label: 'Date Added',
                        value: _formatDateTime(song.dateAdded),
                      ),
                      if (lastModified != null) ...[
                        const Divider(color: Color(0xFF242436), height: 1),
                        _MetadataCopyRow(
                          icon: Icons.update_rounded,
                          label: 'Last Modified',
                          value: _formatDateTime(lastModified),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // Action Button: Edit Details
                Container(
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7C3AED), Color(0xFF6366F1)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7C3AED).withAlpha(80),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.of(context).pop();
                        SongMetadataEditorSheet.show(context, song);
                      },
                      child: const Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.edit_note_rounded, color: Colors.white, size: 22),
                            SizedBox(width: 8),
                            Text(
                              'Edit Song Details & Tags',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardContainer extends StatelessWidget {
  const _CardContainer({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: const TextStyle(
              color: Color(0xFFA78BFA),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF161624),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF26263A), width: 0.8),
          ),
          child: child,
        ),
      ],
    );
  }
}

class _MetricItem extends StatelessWidget {
  const _MetricItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1D1D2E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF2E2E44), width: 0.6),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withAlpha(35),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataCopyRow extends StatelessWidget {
  const _MetadataCopyRow({
    required this.icon,
    required this.label,
    required this.value,
    this.badge,
    this.isPath = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? badge;
  final bool isPath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: const Color(0xFF818CF8)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      color: AppColors.textPrimaryDark,
                      fontSize: isPath ? 11.5 : 13.5,
                      fontWeight: isPath ? FontWeight.w400 : FontWeight.w600,
                      fontFamily: isPath ? 'monospace' : null,
                    ),
                    maxLines: isPath ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (badge != null)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: AppColors.brandPurple.withAlpha(45),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.brandPurple.withAlpha(80), width: 0.6),
                ),
                child: Text(
                  badge!,
                  style: const TextStyle(
                    color: Color(0xFFC4B5FD),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            if (onTap != null)
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.copy_rounded,
                  size: 14,
                  color: Color(0xFFA5B4FC),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
