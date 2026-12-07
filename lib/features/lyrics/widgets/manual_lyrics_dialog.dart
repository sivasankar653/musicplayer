import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/song_model.dart';
import '../models/lyrics_model.dart';
import '../providers/lyrics_state_provider.dart';
import '../utils/telugu_lyrics_matcher.dart';
import 'lyrics_candidate_preview_sheet.dart';
import 'manual_lyrics_editor_sheet.dart';

/// Interactive modal sheet allowing the user to search online lyrics manually
/// and select the correct match for their track.
class ManualLyricsDialog extends ConsumerStatefulWidget {
  const ManualLyricsDialog({
    super.key,
    required this.song,
  });

  final ApexSong song;

  static Future<void> show(BuildContext context, ApexSong song) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ManualLyricsDialog(song: song),
    );
  }

  @override
  ConsumerState<ManualLyricsDialog> createState() => _ManualLyricsDialogState();
}

class _ManualLyricsDialogState extends ConsumerState<ManualLyricsDialog> {
  late TextEditingController _searchController;
  List<SongLyrics> _results = [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _showTagOptions = true;

  String get _cleanTitle {
    final pure = TeluguLyricsMatcher.cleanTitle(widget.song.title).trim();
    return pure.isNotEmpty ? pure : widget.song.displayTitle;
  }

  String get _cleanArtist => widget.song.artist.trim();
  String get _cleanAlbum => widget.song.album.trim();

  bool _isFieldInSearch(String text) {
    if (text.trim().isEmpty) return false;
    final current = _searchController.text.toLowerCase();
    return current.contains(text.trim().toLowerCase());
  }

  void _toggleField(String text) {
    final val = text.trim();
    if (val.isEmpty) return;

    String current = _searchController.text.trim();
    if (_isFieldInSearch(val)) {
      // Remove val from current search (case-insensitive)
      final escaped = RegExp.escape(val);
      current = current.replaceAll(RegExp(escaped, caseSensitive: false), '').trim();
      current = current.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
      _searchController.text = current;
    } else {
      if (current.isEmpty) {
        _searchController.text = val;
      } else {
        _searchController.text = '$current $val';
      }
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    final cleanTitle = TeluguLyricsMatcher.cleanTitle(widget.song.title);
    final cleanFilename = TeluguLyricsMatcher.cleanFilename(widget.song.path);
    final bestTitle = (cleanTitle.isNotEmpty &&
            cleanTitle.toLowerCase() != 'unknown' &&
            !RegExp(r'^\d+$').hasMatch(cleanTitle))
        ? cleanTitle
        : (cleanFilename.isNotEmpty ? cleanFilename : widget.song.displayTitle);
    _searchController = TextEditingController(text: bestTitle);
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

  Future<void> _performSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _showTagOptions = false; // shift layout and reveal lyric layout!
    });

    try {
      final repo = ref.read(lyricsRepositoryProvider);
      final results = await repo.search(query, targetSong: widget.song);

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

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75 + (bottomInset > 0 ? 100 : 0),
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
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, color: AppColors.brandPurple, size: 22),
                const SizedBox(width: 8),
                const Text(
                  'Search Lyrics Online',
                  style: TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.textSecondaryDark),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Search text field + Search button + Options button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.darkCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.darkBorder),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: AppColors.textPrimaryDark, fontSize: 14),
                      decoration: const InputDecoration(
                        hintText: 'Song title, movie name, or artist...',
                        hintStyle: TextStyle(color: AppColors.textTertiaryDark, fontSize: 13),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      onSubmitted: (_) => _performSearch(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _performSearch,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  ),
                  child: const Text('Search', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: _showTagOptions ? 'Hide song tags' : 'Show song tags (Title, Artist, Album)',
                  style: IconButton.styleFrom(
                    backgroundColor: _showTagOptions
                        ? AppColors.brandPurple.withAlpha(50)
                        : AppColors.darkCard,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: _showTagOptions
                            ? AppColors.brandPurple
                            : AppColors.darkBorder,
                      ),
                    ),
                    padding: const EdgeInsets.all(12),
                  ),
                  icon: Icon(
                    _showTagOptions ? Icons.tune_rounded : Icons.tune_outlined,
                    color: _showTagOptions ? AppColors.brandPurple : AppColors.textSecondaryDark,
                    size: 20,
                  ),
                  onPressed: () {
                    setState(() => _showTagOptions = !_showTagOptions);
                  },
                ),
              ],
            ),
          ),

          // Options row (Title, Artist, Album with + - icon for each)
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            child: _showTagOptions
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 10, AppSpacing.lg, 2),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          _buildTagOption('Title', _cleanTitle),
                          _buildTagOption('Artist', _cleanArtist),
                          _buildTagOption('Album', _cleanAlbum),
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          const SizedBox(height: 10),

          // Results body
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.brandPurple),
                  )
                : _errorMessage != null
                    ? Center(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      )
                    : _results.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'No matching lyrics found.\nTry searching with movie name or Telugu spelling.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.textSecondaryDark,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      ManualLyricsEditorSheet.show(
                                          context, widget.song);
                                    },
                                    icon: const Icon(Icons.edit_note_rounded,
                                        size: 16),
                                    label: const Text(
                                        'Type / Paste Lyrics Manually'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.brandCyan,
                                      side: const BorderSide(
                                          color: AppColors.brandCyan),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            itemCount: _results.length,
                            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                            itemBuilder: (context, index) {
                              final candidate = _results[index];
                              return _CandidateTile(
                                candidate: candidate,
                                onSelect: () async {
                                  final applied =
                                      await LyricsCandidatePreviewSheet.show(
                                    context,
                                    song: widget.song,
                                    candidate: candidate,
                                  );
                                  if (applied == true && context.mounted) {
                                    Navigator.of(context).pop();
                                  }
                                },
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagOption(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    final isAdded = _isFieldInSearch(value);

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => _toggleField(value),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isAdded
                ? AppColors.brandPurple.withAlpha(45)
                : AppColors.darkCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isAdded ? AppColors.brandPurple : AppColors.darkBorder,
              width: isAdded ? 1.2 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isAdded ? Icons.remove_circle_rounded : Icons.add_circle_rounded,
                size: 15,
                color: isAdded ? Colors.redAccent : AppColors.brandCyan,
              ),
              const SizedBox(width: 6),
              Text(
                '$label: ',
                style: TextStyle(
                  color: isAdded ? Colors.white : AppColors.textTertiaryDark,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Text(
                  value,
                  style: TextStyle(
                    color: isAdded ? Colors.white : AppColors.textSecondaryDark,
                    fontSize: 12,
                    fontWeight: isAdded ? FontWeight.w600 : FontWeight.normal,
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

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({
    required this.candidate,
    required this.onSelect,
  });

  final SongLyrics candidate;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final badgeColor = candidate.syncType == LyricsSyncType.word
        ? AppColors.brandPink
        : candidate.syncType == LyricsSyncType.line
            ? AppColors.brandPurple
            : AppColors.textTertiaryDark;

    final badgeLabel = candidate.syncType == LyricsSyncType.word
        ? 'Word Karaoke · ${candidate.lines.length} lines'
        : candidate.syncType == LyricsSyncType.line
            ? 'Synced LRC · ${candidate.lines.length} lines'
            : 'Plain Text · ${candidate.lines.length} lines';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.darkBorder, width: 0.6),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        title: Text(
          candidate.title,
          style: const TextStyle(
            color: AppColors.textPrimaryDark,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              '${candidate.artist} · ${candidate.album}',
              style: const TextStyle(
                color: AppColors.textSecondaryDark,
                fontSize: 12,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: badgeColor.withAlpha(35),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: badgeColor, width: 0.6),
              ),
              child: Text(
                badgeLabel,
                style: TextStyle(
                  color: badgeColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        trailing: ElevatedButton(
          onPressed: onSelect,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandPurple.withAlpha(40),
            foregroundColor: AppColors.brandPurple,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: const Text('Apply'),
        ),
      ),
    );
  }
}
