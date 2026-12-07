import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/song_model.dart';
import '../../../shared/widgets/artwork_widget.dart';
import '../../lyrics/utils/telugu_lyrics_matcher.dart';
import '../services/artwork_search_service.dart';

class ArtworkSearchResult {
  const ArtworkSearchResult({
    this.bytes,
    this.suggestedTitle,
    this.suggestedArtist,
    this.suggestedAlbum,
    this.suggestedGenre,
    this.suggestedYear,
    this.suggestedTrackNumber,
  });

  final Uint8List? bytes;
  final String? suggestedTitle;
  final String? suggestedArtist;
  final String? suggestedAlbum;
  final String? suggestedGenre;
  final int? suggestedYear;
  final int? suggestedTrackNumber;
}

/// Modal bottom sheet allowing users to search online for album cover art
/// or full song tags by song title, artist, or album name.
class ArtworkSearchSheet extends ConsumerStatefulWidget {
  const ArtworkSearchSheet({
    super.key,
    required this.song,
    this.initialTitle,
    this.initialArtist,
    this.initialAlbum,
    this.isTagMode = false,
  });

  final ApexSong song;
  final String? initialTitle;
  final String? initialArtist;
  final String? initialAlbum;
  final bool isTagMode;

  static Future<ArtworkSearchResult?> show(
    BuildContext context,
    ApexSong song, {
    String? initialTitle,
    String? initialArtist,
    String? initialAlbum,
    bool isTagMode = false,
  }) {
    return showModalBottomSheet<ArtworkSearchResult>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ArtworkSearchSheet(
        song: song,
        initialTitle: initialTitle,
        initialArtist: initialArtist,
        initialAlbum: initialAlbum,
        isTagMode: isTagMode,
      ),
    );
  }

  @override
  ConsumerState<ArtworkSearchSheet> createState() => _ArtworkSearchSheetState();
}

class _ArtworkSearchSheetState extends ConsumerState<ArtworkSearchSheet> {
  final ArtworkSearchService _service = ArtworkSearchService();
  late final TextEditingController _searchController;

  List<OnlineArtworkResult> _results = [];
  bool _isLoading = false;
  bool _isDownloading = false;
  String? _errorMessage;
  OnlineArtworkResult? _previewItem;
  Uint8List? _previewBytes;
  bool _includeCoverArt = true;

  String get _cleanTitle {
    final raw = widget.initialTitle?.trim().isNotEmpty == true
        ? widget.initialTitle!.trim()
        : widget.song.title;
    final pure = TeluguLyricsMatcher.cleanTitle(raw).trim();
    return pure.isNotEmpty ? pure : widget.song.displayTitle;
  }

  String get _cleanArtist =>
      (widget.initialArtist?.trim().isNotEmpty == true
          ? widget.initialArtist!
          : widget.song.artist)
          .trim();

  String get _cleanAlbum =>
      (widget.initialAlbum?.trim().isNotEmpty == true
          ? widget.initialAlbum!
          : widget.song.album)
          .trim();

  @override
  void initState() {
    super.initState();
    final albumValid = _cleanAlbum.isNotEmpty &&
        _cleanAlbum.toLowerCase() != '<unknown>' &&
        _cleanAlbum.toLowerCase() != 'unknown';
    final initialQuery = albumValid ? _cleanAlbum : _cleanTitle;

    _searchController = TextEditingController(text: initialQuery);
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _performSearch();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isFieldInSearch(String text) {
    if (text.trim().isEmpty) return false;
    return _searchController.text.toLowerCase().contains(text.trim().toLowerCase());
  }

  void _toggleField(String text) {
    final val = text.trim();
    if (val.isEmpty) return;

    String current = _searchController.text.trim();
    if (_isFieldInSearch(val)) {
      final escaped = RegExp.escape(val);
      current = current.replaceAll(RegExp(escaped, caseSensitive: false), '').trim();
      current = current.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
      _searchController.text = current;
    } else {
      _searchController.text = current.isEmpty ? val : '$current $val';
    }
    setState(() {});
  }

  Future<void> _performSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await _service.search(query);
      if (mounted) {
        setState(() {
          _results = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Search failed: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _selectArtwork(OnlineArtworkResult item) async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);

    final bytes = await _service.downloadImageBytes(item.highResUrl);
    if (!mounted) return;

    setState(() => _isDownloading = false);
    if (!widget.isTagMode && (bytes == null || bytes.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to download cover art. Try another.')),
      );
      return;
    }

    if (widget.isTagMode) {
      setState(() {
        _previewItem = item;
        _previewBytes = bytes;
        _includeCoverArt = bytes != null && bytes.isNotEmpty;
      });
      return;
    }

    Navigator.of(context).pop(
      ArtworkSearchResult(
        bytes: bytes,
        suggestedTitle: item.title,
        suggestedArtist: item.artist,
        suggestedAlbum: item.album,
        suggestedGenre: item.genre,
        suggestedYear: item.year,
        suggestedTrackNumber: item.trackNumber,
      ),
    );
  }

  void _applyPreviewedTags() {
    final item = _previewItem;
    if (item == null) return;
    Navigator.of(context).pop(
      ArtworkSearchResult(
        bytes: _includeCoverArt ? _previewBytes : null,
        suggestedTitle: item.title,
        suggestedArtist: item.artist,
        suggestedAlbum: item.album,
        suggestedGenre: item.genre,
        suggestedYear: item.year,
        suggestedTrackNumber: item.trackNumber,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.82 + (bottomInset > 0 ? 60 : 0),
      decoration: const BoxDecoration(
        color: Color(0xFF141420),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AppColors.darkBorder, width: 0.8)),
      ),
      child: Column(
        children: [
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
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: AppColors.textPrimaryDark, size: 20),
                  onPressed: () {
                    if (_previewItem != null) {
                      setState(() => _previewItem = null);
                    } else {
                      Navigator.of(context).pop();
                    }
                  },
                ),
                Text(
                  _previewItem != null
                      ? 'Preview Tags'
                      : (widget.isTagMode ? 'Download Tags' : 'Search Album Art'),
                  style: const TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (_isDownloading)
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: AppColors.textSecondaryDark),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
              ],
            ),
          ),

          if (_previewItem != null)
            Expanded(child: _buildTagPreview(_previewItem!, accent))
          else ...[
            // Search input
            Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: AppColors.textPrimaryDark, fontSize: 14),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _performSearch(),
                    decoration: InputDecoration(
                      hintText: 'Search album name or song title...',
                      hintStyle: const TextStyle(color: AppColors.textTertiaryDark),
                      filled: true,
                      fillColor: AppColors.darkCard,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.darkBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.darkBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: accent),
                      ),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded,
                                  size: 18, color: AppColors.textTertiaryDark),
                              onPressed: () => _searchController.clear(),
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isLoading ? null : _performSearch,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Icon(Icons.search_rounded, size: 20),
                ),
              ],
            ),
          ),

          // Quick tag pills (+ / - Title, Artist, Album)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 10, AppSpacing.lg, 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildTagPill('Title', _cleanTitle, accent),
                  if (_cleanAlbum.isNotEmpty &&
                      _cleanAlbum.toLowerCase() != '<unknown>')
                    _buildTagPill('Album', _cleanAlbum, accent),
                  if (_cleanArtist.isNotEmpty &&
                      _cleanArtist.toLowerCase() != '<unknown>')
                    _buildTagPill('Artist', _cleanArtist, accent),
                ],
              ),
            ),
          ),

          const Divider(color: AppColors.darkBorder, height: 1),

          // Results Grid
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: accent))
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(color: AppColors.textSecondaryDark),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : _results.isEmpty
                        ? const Center(
                            child: Text(
                              'No cover art found.\nTry searching by movie/album or song name.',
                              style: TextStyle(color: AppColors.textSecondaryDark),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : widget.isTagMode
                            ? ListView.separated(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                physics: const BouncingScrollPhysics(),
                                itemCount: _results.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final item = _results[index];
                                  final metaParts = <String>[
                                    if (item.artist.isNotEmpty) item.artist,
                                    if (item.album.isNotEmpty) item.album,
                                    if (item.year != null) '${item.year}',
                                    if (item.genre?.isNotEmpty == true)
                                      item.genre!,
                                  ];
                                  return ListTile(
                                    tileColor: AppColors.darkCard,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: const BorderSide(
                                          color: AppColors.darkBorder),
                                    ),
                                    leading: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(
                                        item.thumbnailUrl,
                                        width: 48,
                                        height: 48,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => const Icon(
                                            Icons.music_note_rounded,
                                            color: AppColors.textTertiaryDark),
                                      ),
                                    ),
                                    title: Text(
                                      item.title.isNotEmpty
                                          ? item.title
                                          : item.album,
                                      style: const TextStyle(
                                        color: AppColors.textPrimaryDark,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      metaParts.join(' · '),
                                      style: const TextStyle(
                                        color: AppColors.textSecondaryDark,
                                        fontSize: 12,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Icon(
                                      Icons.download_rounded,
                                      color: accent,
                                    ),
                                    onTap: () => _selectArtwork(item),
                                  );
                                },
                              )
                            : GridView.builder(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            physics: const BouncingScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              childAspectRatio: 0.76,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 14,
                            ),
                            itemCount: _results.length,
                            itemBuilder: (context, index) {
                              final item = _results[index];
                              return GestureDetector(
                                onTap: () => _selectArtwork(item),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: AppColors.darkCard,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: AppColors.darkBorder),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(11),
                                          child: Image.network(
                                            item.thumbnailUrl,
                                            fit: BoxFit.cover,
                                            width: double.infinity,
                                            height: double.infinity,
                                            errorBuilder: (_, _, _) => const Center(
                                              child: Icon(Icons.broken_image_rounded,
                                                  color: AppColors.textTertiaryDark),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      item.album.isNotEmpty ? item.album : item.title,
                                      style: const TextStyle(
                                        color: AppColors.textPrimaryDark,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                      Text(
                                      item.artist,
                                      style: const TextStyle(
                                        color: AppColors.textTertiaryDark,
                                        fontSize: 10,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
          ),
          ],
        ],
      ),
    );
  }

  Widget _buildTagPreview(OnlineArtworkResult item, Color accent) {
    final oldTitle = widget.initialTitle?.trim().isNotEmpty == true
        ? widget.initialTitle!.trim()
        : widget.song.displayTitle;
    final oldArtist = widget.initialArtist?.trim().isNotEmpty == true
        ? widget.initialArtist!.trim()
        : widget.song.artist;
    final oldAlbum = widget.initialAlbum?.trim().isNotEmpty == true
        ? widget.initialAlbum!.trim()
        : widget.song.album;
    final oldGenre = widget.song.genre ?? '';
    final oldYear = widget.song.year?.toString() ?? '';
    final oldTrack = widget.song.trackNumber?.toString() ?? '';

    return Column(
      children: [
        const Divider(color: AppColors.darkBorder, height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            physics: const BouncingScrollPhysics(),
            children: [
              // Cover Art Comparison Card
              if (_previewBytes != null && _previewBytes!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.darkCard,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.darkBorder),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Album Cover',
                            style: TextStyle(
                              color: AppColors.textPrimaryDark,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Checkbox(
                            value: _includeCoverArt,
                            activeColor: accent,
                            onChanged: (v) =>
                                setState(() => _includeCoverArt = v ?? true),
                          ),
                          const Text(
                            'Apply cover',
                            style: TextStyle(
                              color: AppColors.textSecondaryDark,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Column(
                            children: [
                              Opacity(
                                opacity: 0.6,
                                child: ArtworkWidget(
                                  id: widget.song.albumId,
                                  songId: widget.song.id,
                                  type: ArtworkType.ALBUM,
                                  size: 72,
                                  borderRadius: 12,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text('Current',
                                  style: TextStyle(
                                      color: AppColors.textTertiaryDark,
                                      fontSize: 11)),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: Icon(Icons.arrow_forward_rounded,
                                color: accent, size: 22),
                          ),
                          Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.memory(
                                  _previewBytes!,
                                  width: 72,
                                  height: 72,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text('New',
                                  style: TextStyle(
                                      color: accent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

              // Field Diff Rows
              _TagDiffCard(
                label: 'Title',
                oldValue: oldTitle,
                newValue: item.title,
                accent: accent,
              ),
              _TagDiffCard(
                label: 'Artist',
                oldValue: oldArtist,
                newValue: item.artist,
                accent: accent,
              ),
              _TagDiffCard(
                label: 'Album',
                oldValue: oldAlbum,
                newValue: item.album,
                accent: accent,
              ),
              if (item.genre?.isNotEmpty == true)
                _TagDiffCard(
                  label: 'Genre',
                  oldValue: oldGenre,
                  newValue: item.genre!,
                  accent: accent,
                ),
              if (item.year != null)
                _TagDiffCard(
                  label: 'Year',
                  oldValue: oldYear,
                  newValue: '${item.year}',
                  accent: accent,
                ),
              if (item.trackNumber != null)
                _TagDiffCard(
                  label: 'Track Number',
                  oldValue: oldTrack,
                  newValue: '${item.trackNumber}',
                  accent: accent,
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, 10, AppSpacing.lg, 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _previewItem = null),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimaryDark,
                      side: const BorderSide(color: AppColors.darkBorder),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    child: const Text('Back'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _applyPreviewedTags,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text(
                      'Apply Tags',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTagPill(String label, String value, Color accent) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    final isAdded = _isFieldInSearch(value);

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => _toggleField(value),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isAdded ? accent.withAlpha(45) : AppColors.darkCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isAdded ? accent : AppColors.darkBorder,
              width: isAdded ? 1.2 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isAdded ? Icons.remove_circle_rounded : Icons.add_circle_rounded,
                size: 14,
                color: isAdded ? Colors.redAccent : accent,
              ),
              const SizedBox(width: 5),
              Text(
                '$label: ',
                style: TextStyle(
                  color: isAdded ? Colors.white : AppColors.textTertiaryDark,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  value,
                  style: TextStyle(
                    color: isAdded ? Colors.white : AppColors.textSecondaryDark,
                    fontSize: 11.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TagDiffCard extends StatelessWidget {
  const _TagDiffCard({
    required this.label,
    required this.oldValue,
    required this.newValue,
    required this.accent,
  });

  final String label;
  final String oldValue;
  final String newValue;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final trimmedOld = oldValue.trim();
    final trimmedNew = newValue.trim();
    if (trimmedNew.isEmpty) return const SizedBox.shrink();
    final isSame = trimmedOld.toLowerCase() == trimmedNew.toLowerCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSame ? AppColors.darkBorder : accent.withAlpha(70),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: AppColors.textTertiaryDark,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 5),
          if (!isSame && trimmedOld.isNotEmpty) ...[
            Text(
              trimmedOld,
              style: TextStyle(
                color: Colors.redAccent.withAlpha(180),
                fontSize: 12.5,
                decoration: TextDecoration.lineThrough,
                decorationColor: Colors.redAccent.withAlpha(180),
              ),
            ),
            const SizedBox(height: 3),
          ],
          Text(
            trimmedNew,
            style: TextStyle(
              color: isSame ? AppColors.textSecondaryDark : Colors.white,
              fontSize: 14,
              fontWeight: isSame ? FontWeight.w500 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

