import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/song_model.dart';
import '../../../data/repositories/custom_artwork_store.dart';
import '../../../shared/providers/infrastructure_providers.dart';
import '../../../shared/widgets/artwork_widget.dart';
import '../../player/providers/artwork_palette_provider.dart';
import '../library_provider.dart';
import '../services/audio_tag_writer_service.dart';
import 'artwork_search_sheet.dart';

/// Interactive modal sheet allowing users to modify track metadata (Title, Artist, Album),
/// with quick-fill suggestions from online lyrics results.
class SongMetadataEditorSheet extends ConsumerStatefulWidget {
  const SongMetadataEditorSheet({
    super.key,
    required this.song,
    this.suggestedTitle,
    this.suggestedArtist,
    this.suggestedAlbum,
    this.onSaved,
  });

  final ApexSong song;
  final String? suggestedTitle;
  final String? suggestedArtist;
  final String? suggestedAlbum;
  final VoidCallback? onSaved;

  static Future<void> show(
    BuildContext context,
    ApexSong song, {
    String? suggestedTitle,
    String? suggestedArtist,
    String? suggestedAlbum,
    VoidCallback? onSaved,
  }) {
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SongMetadataEditorSheet(
        song: song,
        suggestedTitle: suggestedTitle,
        suggestedArtist: suggestedArtist,
        suggestedAlbum: suggestedAlbum,
        onSaved: onSaved,
      ),
    );
  }

  @override
  ConsumerState<SongMetadataEditorSheet> createState() =>
      _SongMetadataEditorSheetState();
}

class _SongMetadataEditorSheetState
    extends ConsumerState<SongMetadataEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _albumController;
  late final TextEditingController _genreController;
  late final TextEditingController _yearController;
  late final TextEditingController _trackController;
  Uint8List? _pendingArtworkBytes;
  bool _removeCustomArtwork = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.suggestedTitle?.isNotEmpty == true
          ? widget.suggestedTitle
          : widget.song.displayTitle,
    );
    _artistController = TextEditingController(
      text: widget.suggestedArtist?.isNotEmpty == true
          ? widget.suggestedArtist
          : widget.song.artist,
    );
    _albumController = TextEditingController(
      text: widget.suggestedAlbum?.isNotEmpty == true
          ? widget.suggestedAlbum
          : widget.song.album,
    );
    _genreController = TextEditingController(
      text: widget.song.genre ?? '',
    );
    _yearController = TextEditingController(
      text: widget.song.year != null ? widget.song.year.toString() : '',
    );
    _trackController = TextEditingController(
      text: widget.song.trackNumber != null
          ? widget.song.trackNumber.toString()
          : '',
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    _genreController.dispose();
    _yearController.dispose();
    _trackController.dispose();
    super.dispose();
  }

  static const _mediaPickerChannel =
      MethodChannel('com.apex.musicplayer/media_picker');

  Future<void> _pickGalleryImage() async {
    try {
      final bytes =
          await _mediaPickerChannel.invokeMethod<Uint8List>('pickImage');
      if (bytes != null && bytes.isNotEmpty && mounted) {
        setState(() {
          _pendingArtworkBytes = bytes;
          _removeCustomArtwork = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open gallery: $e')),
        );
      }
    }
  }

  Future<void> _openArtworkSearch() async {
    final result = await ArtworkSearchSheet.show(
      context,
      widget.song,
      initialTitle: _titleController.text,
      initialArtist: _artistController.text,
      initialAlbum: _albumController.text,
    );
    if (result != null && result.bytes != null && mounted) {
      setState(() {
        _pendingArtworkBytes = result.bytes;
        _removeCustomArtwork = false;
      });
    }
  }

  Future<void> _openDownloadTags() async {
    final result = await ArtworkSearchSheet.show(
      context,
      widget.song,
      initialTitle: _titleController.text,
      initialArtist: _artistController.text,
      initialAlbum: _albumController.text,
      isTagMode: true,
    );
    if (result != null && mounted) {
      setState(() {
        if (result.suggestedTitle?.isNotEmpty == true) {
          _titleController.text = result.suggestedTitle!;
        }
        if (result.suggestedArtist?.isNotEmpty == true) {
          _artistController.text = result.suggestedArtist!;
        }
        if (result.suggestedAlbum?.isNotEmpty == true) {
          _albumController.text = result.suggestedAlbum!;
        }
        if (result.suggestedGenre?.isNotEmpty == true) {
          _genreController.text = result.suggestedGenre!;
        }
        if (result.suggestedYear != null) {
          _yearController.text = '${result.suggestedYear}';
        }
        if (result.suggestedTrackNumber != null) {
          _trackController.text = '${result.suggestedTrackNumber}';
        }
        if (result.bytes != null && result.bytes!.isNotEmpty) {
          _pendingArtworkBytes = result.bytes;
          _removeCustomArtwork = false;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Tags downloaded — tap Save to apply'),
          backgroundColor: Theme.of(context).colorScheme.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _saveMetadata() async {
    final title = _titleController.text.trim();
    final artist = _artistController.text.trim();
    final album = _albumController.text.trim();
    final genre = _genreController.text.trim();
    final year = int.tryParse(_yearController.text.trim());
    final track = int.tryParse(_trackController.text.trim());

    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Song title cannot be empty')),
      );
      return;
    }

    bool writeDirectToFile = ref.read(directMetadataWriteProvider);
    if (!writeDirectToFile) {
      final accent = Theme.of(context).colorScheme.primary;
      final choice = await showDialog<String>(
        context: context,
        builder: (dCtx) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A28),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Write to Music File?',
            style: TextStyle(color: AppColors.textPrimaryDark, fontSize: 17, fontWeight: FontWeight.w700),
          ),
          content: const Text(
            'Do you want to embed these updated tags & album art directly into the audio file so other music players and Android also see them?',
            style: TextStyle(color: AppColors.textSecondaryDark, fontSize: 13.5, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, 'app_only'),
              child: const Text('App Only', style: TextStyle(color: AppColors.textSecondaryDark)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dCtx, 'always'),
              child: Text('Always Write', style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dCtx, 'file'),
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Write to File'),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      if (choice == 'file') {
        writeDirectToFile = true;
      } else if (choice == 'always') {
        writeDirectToFile = true;
        ref.read(directMetadataWriteProvider.notifier).state = true;
        await ref.read(sharedPreferencesProvider).setBool('direct_metadata_write', true);
      }
    }

    setState(() => _isSaving = true);

    try {
      final repo = ref.read(libraryRepositoryProvider);
      await repo.updateSongMetadata(
        songId: widget.song.id,
        title: title,
        artist: artist,
        album: album,
        genre: genre.isNotEmpty ? genre : null,
        year: year,
        trackNumber: track,
      );

      // Save or clear custom album artwork if changed
      String? savedArtworkPath = CustomArtworkStore.instance.getPath(songId: widget.song.id);
      if (_pendingArtworkBytes != null) {
        savedArtworkPath = await CustomArtworkStore.instance.saveArtworkBytes(
          songId: widget.song.id,
          albumId: widget.song.albumId,
          bytes: _pendingArtworkBytes!,
        );
        ref.read(customArtworkVersionProvider.notifier).state++;
        ref.invalidate(artworkPaletteProvider(widget.song.albumId));
        ref.invalidate(artworkPaletteProvider(widget.song.id));
      } else if (_removeCustomArtwork) {
        savedArtworkPath = null;
        await CustomArtworkStore.instance.clearArtwork(
          songId: widget.song.id,
          albumId: widget.song.albumId,
        );
        ref.read(customArtworkVersionProvider.notifier).state++;
        ref.invalidate(artworkPaletteProvider(widget.song.albumId));
        ref.invalidate(artworkPaletteProvider(widget.song.id));
      }

      // Immediately propagate updated metadata & artwork to audio handler so Now Playing & notification update instantly!
      ref.read(audioHandlerProvider).updateSongMetadata(
        songId: widget.song.id,
        title: title,
        artist: artist,
        album: album,
        genre: genre.isNotEmpty ? genre : null,
        year: year,
        trackNumber: track,
      );

      TagWriteResult? fileWriteResult;
      if (writeDirectToFile) {
        fileWriteResult = await AudioTagWriterService.instance.writeTags([
          TagWriteRequest(
            songId: widget.song.id,
            filePath: widget.song.path,
            title: title,
            artist: artist,
            album: album,
            genre: genre.isNotEmpty ? genre : null,
            year: year,
            trackNumber: track,
            artworkPath: savedArtworkPath,
            clearArtwork: _removeCustomArtwork,
          ),
        ]);
        if (fileWriteResult.updatedCount > 0) {
          repo.clearCache();
        }
      }

      ref.invalidate(allSongsProvider);
      ref.invalidate(allAlbumsProvider);
      ref.invalidate(allArtistsProvider);
      ref.invalidate(allGenresProvider);
      widget.onSaved?.call();

      if (mounted) {
        final accent = Theme.of(context).colorScheme.primary;
        Navigator.of(context).pop();
        final msg = fileWriteResult == null
            ? 'Updated "$title" in APEX'
            : fileWriteResult.denied
                ? 'Saved in APEX (file write permission denied)'
                : fileWriteResult.updatedCount > 0
                    ? 'Updated "$title" directly in music file'
                    : 'Saved in APEX (file format not writable)';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: accent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save metadata: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final hasSuggestions = widget.suggestedTitle?.isNotEmpty == true ||
        widget.suggestedArtist?.isNotEmpty == true ||
        widget.suggestedAlbum?.isNotEmpty == true;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90 + (bottomInset > 0 ? 60 : 0),
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF141420),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AppColors.darkBorder, width: 0.8)),
      ),
      child: Stack(
        children: [
          Column(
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
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 8),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _openArtworkSearch,
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: _pendingArtworkBytes != null
                            ? Image.memory(
                                _pendingArtworkBytes!,
                                width: 46,
                                height: 46,
                                fit: BoxFit.cover,
                              )
                            : ArtworkWidget(
                                id: widget.song.albumId,
                                songId: widget.song.id,
                                type: ArtworkType.ALBUM,
                                size: 46,
                                borderRadius: 10,
                              ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.edit_rounded,
                              size: 10, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Edit Song Details',
                        style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Modify title, artist, or movie/album name',
                        style: TextStyle(
                          color: AppColors.textSecondaryDark,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.textSecondaryDark),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          const Divider(color: AppColors.darkBorder, height: 1),

          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                14,
                AppSpacing.lg,
                bottomInset + 20,
              ),
              children: [
                // Large Centered Album Artwork with Gallery, Online, and Delete actions
                Center(
                  child: SizedBox(
                    width: 176,
                    height: 176,
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: _pendingArtworkBytes != null
                              ? Image.memory(
                                  _pendingArtworkBytes!,
                                  width: 176,
                                  height: 176,
                                  fit: BoxFit.cover,
                                )
                              : ArtworkWidget(
                                  id: widget.song.albumId,
                                  songId: widget.song.id,
                                  type: ArtworkType.ALBUM,
                                  size: 176,
                                  borderRadius: 20,
                                ),
                        ),
                        Positioned(
                          left: 8,
                          right: 8,
                          bottom: 8,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _ArtActionIconButton(
                                icon: Icons.edit_rounded,
                                tooltip: 'Pick from Gallery',
                                onTap: _pickGalleryImage,
                              ),
                              _ArtActionIconButton(
                                icon: Icons.cloud_download_rounded,
                                tooltip: 'Search Online Cover',
                                onTap: _openArtworkSearch,
                              ),
                              _ArtActionIconButton(
                                icon: Icons.delete_outline_rounded,
                                iconColor: Colors.redAccent,
                                tooltip: 'Delete / Reset Cover',
                                onTap: () {
                                  setState(() {
                                    _pendingArtworkBytes = null;
                                    _removeCustomArtwork = true;
                                  });
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Custom artwork cleared — tap Save to apply'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Full-width Download Tags pill button (free & unlocked)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _openDownloadTags,
                    icon: const Icon(Icons.cloud_download_rounded, size: 19),
                    label: const Text(
                      'Download tags',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary.withAlpha(45),
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.primary.withAlpha(90),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // If online suggestions available, show clean suggestion card
                if (hasSuggestions) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.brandPurple.withAlpha(25),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.brandPurple.withAlpha(80)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.auto_awesome_rounded,
                                color: AppColors.brandPurple, size: 18),
                            const SizedBox(width: 8),
                            const Text(
                              'Found Online Metadata',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () {
                                if (widget.suggestedTitle?.isNotEmpty == true) {
                                  _titleController.text = widget.suggestedTitle!;
                                }
                                if (widget.suggestedArtist?.isNotEmpty == true) {
                                  _artistController.text = widget.suggestedArtist!;
                                }
                                if (widget.suggestedAlbum?.isNotEmpty == true) {
                                  _albumController.text = widget.suggestedAlbum!;
                                }
                              },
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Use All', style: TextStyle(color: AppColors.brandPurple)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (widget.suggestedTitle?.isNotEmpty == true)
                          _SuggestionChip(
                            label: 'Title',
                            value: widget.suggestedTitle!,
                            onTap: () => setState(() => _titleController.text = widget.suggestedTitle!),
                          ),
                        if (widget.suggestedArtist?.isNotEmpty == true)
                          _SuggestionChip(
                            label: 'Artist',
                            value: widget.suggestedArtist!,
                            onTap: () => setState(() => _artistController.text = widget.suggestedArtist!),
                          ),
                        if (widget.suggestedAlbum?.isNotEmpty == true)
                          _SuggestionChip(
                            label: 'Album',
                            value: widget.suggestedAlbum!,
                            onTap: () => setState(() => _albumController.text = widget.suggestedAlbum!),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                ],

                // Title Input
                const Text(
                  'Song Title',
                  style: TextStyle(
                    color: AppColors.textSecondaryDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                _InputField(
                  controller: _titleController,
                  hint: 'Enter song title...',
                  icon: Icons.title_rounded,
                ),

                const SizedBox(height: 16),

                // Artist Input
                const Text(
                  'Artist(s) / Singer(s)',
                  style: TextStyle(
                    color: AppColors.textSecondaryDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                _InputField(
                  controller: _artistController,
                  hint: 'Enter artist or singer names...',
                  icon: Icons.person_rounded,
                ),

                const SizedBox(height: 16),

                // Album Input
                const Text(
                  'Album / Movie Name',
                  style: TextStyle(
                    color: AppColors.textSecondaryDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                _InputField(
                  controller: _albumController,
                  hint: 'Enter album or movie name...',
                  icon: Icons.album_rounded,
                ),

                const SizedBox(height: 16),

                // Genre Input
                const Text(
                  'Genre',
                  style: TextStyle(
                    color: AppColors.textSecondaryDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                _InputField(
                  controller: _genreController,
                  hint: 'Enter genre (e.g. Telugu, Soundtrack, Pop)...',
                  icon: Icons.music_note_rounded,
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      'Telugu',
                      'Soundtrack',
                      'Bollywood',
                      'Pop',
                      'Melody',
                      'Classical',
                      'Folk',
                      'Rock',
                      'Devotional'
                    ].map((g) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          label: Text(g, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                          backgroundColor: AppColors.darkCard,
                          side: const BorderSide(color: AppColors.darkBorder, width: 0.5),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          onPressed: () {
                            setState(() => _genreController.text = g);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),

                const SizedBox(height: 16),

                // Year & Track Number in a 2-column row
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Year',
                            style: TextStyle(
                              color: AppColors.textSecondaryDark,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _InputField(
                            controller: _yearController,
                            hint: 'e.g. 2024',
                            icon: Icons.calendar_today_rounded,
                            keyboardType: TextInputType.number,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Track #',
                            style: TextStyle(
                              color: AppColors.textSecondaryDark,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _InputField(
                            controller: _trackController,
                            hint: 'e.g. 1',
                            icon: Icons.format_list_numbered_rounded,
                            keyboardType: TextInputType.number,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 84),
              ],
            ),
          ),
        ],
      ),
      Positioned(
        right: 20,
        bottom: 20 + bottomInset,
        child: FloatingActionButton(
          onPressed: _isSaving ? null : _saveMetadata,
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: Colors.white,
          tooltip: 'Save Changes',
          child: _isSaving
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.2),
                )
              : const Icon(Icons.save_rounded),
        ),
      ),
    ],
  ),
);
  }
}

class _ArtActionIconButton extends StatelessWidget {
  const _ArtActionIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withAlpha(165),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 18, color: iconColor),
          ),
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Text(
                '$label: ',
                style: const TextStyle(color: AppColors.textTertiaryDark, fontSize: 11),
              ),
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_downward_rounded, size: 14, color: AppColors.brandPurple),
            ],
          ),
        ),
      ),
    );
  }
}

class _InputField extends StatelessWidget {
  const _InputField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        style: const TextStyle(color: AppColors.textPrimaryDark, fontSize: 14),
        decoration: InputDecoration(
          prefixIcon: Icon(icon, color: AppColors.brandPurple, size: 20),
          hintText: hint,
          hintStyle: const TextStyle(color: AppColors.textTertiaryDark, fontSize: 13),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
    );
  }
}
