import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/database/apex_database.dart';
import '../../../data/models/song_model.dart';
import '../../../shared/providers/infrastructure_providers.dart';
import '../../../shared/widgets/artwork_widget.dart';
import '../../library/library_provider.dart';
import '../../library/services/audio_tag_writer_service.dart';
import '../../lyrics/parsers/lrc_parser.dart';
import '../../lyrics/providers/lyrics_state_provider.dart';

/// Bottom sheet in Settings with 3 tabs (Album Art, Tags, Lyrics) allowing users
/// to embed previously saved app edits directly into their audio files.
class MetadataIntegrationSheet extends ConsumerStatefulWidget {
  const MetadataIntegrationSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const MetadataIntegrationSheet(),
    );
  }

  @override
  ConsumerState<MetadataIntegrationSheet> createState() =>
      _MetadataIntegrationSheetState();
}

class _MetadataIntegrationSheetState
    extends ConsumerState<MetadataIntegrationSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _isLoading = true;
  bool _isWriting = false;

  List<({ApexSong song, String artPath})> _artItems = [];
  List<({ApexSong song, Map<String, dynamic> tags})> _tagItems = [];
  List<({ApexSong song, String lyrics, bool isSynced, int offsetMs})>
      _lyricsItems = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadEditedItems();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadEditedItems() async {
    setState(() => _isLoading = true);
    try {
      final songs = await ref.read(allSongsProvider.future);
      final songMap = {for (final s in songs) s.id: s};

      final customArts = await ApexDatabase.instance.getAllCustomArtworks();
      final overrides = await ApexDatabase.instance.getAllSongOverrides();
      final cachedLyrics = await ApexDatabase.instance.getAllCachedLyrics();

      final artList = <({ApexSong song, String artPath})>[];
      for (final row in customArts) {
        final sid = row['song_id'] as int;
        final path = (row['artwork_path'] as String?) ?? '';
        final song = songMap[sid];
        if (song != null && path.isNotEmpty && File(path).existsSync()) {
          artList.add((song: song, artPath: path));
        }
      }

      final tagList = <({ApexSong song, Map<String, dynamic> tags})>[];
      for (final entry in overrides.entries) {
        final song = songMap[entry.key];
        final t = entry.value;
        final hasTag = ((t['title'] as String?) ?? '').isNotEmpty ||
            ((t['artist'] as String?) ?? '').isNotEmpty ||
            ((t['album'] as String?) ?? '').isNotEmpty ||
            ((t['genre'] as String?) ?? '').isNotEmpty ||
            t['year'] != null ||
            t['track_number'] != null;
        if (song != null && hasTag) {
          tagList.add((song: song, tags: t));
        }
      }

      final lyricsList =
          <({ApexSong song, String lyrics, bool isSynced, int offsetMs})>[];
      final seenLyricsSongIds = <int>{};
      final prefs = ref.read(sharedPreferencesProvider);
      final lyricsRepo = ref.read(lyricsRepositoryProvider);
      for (final row in cachedLyrics) {
        final sid = row['song_id'] as int?;
        if (sid == null || !seenLyricsSongIds.add(sid)) continue;
        final song = songMap[sid];
        if (song == null) continue;
        final synced = (row['synced_lyrics'] as String?)?.trim() ?? '';
        final plain = (row['plain_lyrics'] as String?)?.trim() ?? '';
        final isSynced = synced.isNotEmpty;
        final rawText = isSynced ? synced : plain;
        if (rawText.isNotEmpty) {
          final trackKey = lyricsRepo.generateTrackKey(song);
          final offsetMs = prefs.getInt('lyrics_offset_${song.id}') ??
              prefs.getInt('lyrics_offset_$trackKey') ??
              (row['offset_ms'] as int?) ??
              0;
          final bakedText = (isSynced && offsetMs != 0)
              ? LrcParser.bakeOffset(rawText, offsetMs)
              : rawText;
          lyricsList.add((
            song: song,
            lyrics: bakedText,
            isSynced: isSynced,
            offsetMs: isSynced ? offsetMs : 0,
          ));
        }
      }

      if (mounted) {
        setState(() {
          _artItems = artList;
          _tagItems = tagList;
          _lyricsItems = lyricsList;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _integrateRequests(
    List<TagWriteRequest> requests,
    String label, {
    List<({ApexSong song, String lyrics, int offsetMs})> bakedLyricsToReset =
        const [],
  }) async {
    if (requests.isEmpty || _isWriting) return;
    setState(() => _isWriting = true);

    final result = await AudioTagWriterService.instance.writeTags(requests);
    if (result.updatedCount > 0) {
      for (final item in bakedLyricsToReset) {
        if (item.offsetMs != 0) {
          await ref
              .read(lyricsProvider.notifier)
              .resetOffsetAfterBake(item.song, item.lyrics);
        }
      }
      ref.read(libraryRepositoryProvider).clearCache();
      ref.invalidate(allSongsProvider);
      ref.invalidate(allAlbumsProvider);
      ref.invalidate(allArtistsProvider);
      ref.invalidate(allGenresProvider);
      if (bakedLyricsToReset.isNotEmpty) {
        await _loadEditedItems();
      }
    }

    if (!mounted) return;
    setState(() => _isWriting = false);

    final accent = Theme.of(context).colorScheme.primary;
    final msg = result.denied
        ? 'Permission denied to modify music files'
        : result.updatedCount > 0
            ? 'Embedded $label into ${result.updatedCount} music file(s)'
            : 'Could not write $label (unsupported format or read-only)';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: result.updatedCount > 0 ? accent : AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      height: MediaQuery.of(context).size.height * 0.84,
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 6),
            child: Row(
              children: [
                Icon(Icons.library_music_rounded, color: accent, size: 22),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Integrate Into Music Files',
                        style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Embed saved edits directly into audio files',
                        style: TextStyle(
                          color: AppColors.textSecondaryDark,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isWriting)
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
          TabBar(
            controller: _tabController,
            indicatorColor: accent,
            labelColor: accent,
            unselectedLabelColor: AppColors.textSecondaryDark,
            tabs: [
              Tab(text: 'Album Art (${_artItems.length})'),
              Tab(text: 'Tags (${_tagItems.length})'),
              Tab(text: 'Lyrics (${_lyricsItems.length})'),
            ],
          ),
          const Divider(color: AppColors.darkBorder, height: 1),
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: accent))
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildArtTab(accent),
                      _buildTagsTab(accent),
                      _buildLyricsTab(accent),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildArtTab(Color accent) {
    if (_artItems.isEmpty) {
      return const _EmptyState(message: 'No edited album artwork found in app.');
    }
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(AppSpacing.base),
            itemCount: _artItems.length,
            itemBuilder: (_, i) {
              final item = _artItems[i];
              return ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    File(item.artPath),
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                  ),
                ),
                title: Text(
                  item.song.displayTitle,
                  style: const TextStyle(color: AppColors.textPrimaryDark, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  item.song.displayArtist,
                  style: const TextStyle(color: AppColors.textSecondaryDark, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: _isWriting
                      ? null
                      : () => _integrateRequests(
                            [
                              TagWriteRequest(
                                songId: item.song.id,
                                filePath: item.song.path,
                                artworkPath: item.artPath,
                              ),
                            ],
                            'album art',
                          ),
                  child: Text('Embed', style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
                ),
              );
            },
          ),
        ),
        _IntegrateAllBar(
          label: 'Integrate All Album Art (${_artItems.length})',
          accent: accent,
          disabled: _isWriting,
          onPressed: () => _integrateRequests(
            _artItems
                .map((e) => TagWriteRequest(
                      songId: e.song.id,
                      filePath: e.song.path,
                      artworkPath: e.artPath,
                    ))
                .toList(),
            'album art',
          ),
        ),
      ],
    );
  }

  Widget _buildTagsTab(Color accent) {
    if (_tagItems.isEmpty) {
      return const _EmptyState(message: 'No edited song tags found in app.');
    }
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(AppSpacing.base),
            itemCount: _tagItems.length,
            itemBuilder: (_, i) {
              final item = _tagItems[i];
              final t = item.tags;
              return ListTile(
                leading: ArtworkWidget(
                  id: item.song.albumId,
                  songId: item.song.id,
                  type: ArtworkType.ALBUM,
                  size: 44,
                  borderRadius: 8,
                ),
                title: Text(
                  (t['title'] as String?)?.isNotEmpty == true
                      ? t['title'] as String
                      : item.song.displayTitle,
                  style: const TextStyle(color: AppColors.textPrimaryDark, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${(t['artist'] as String?) ?? item.song.displayArtist} · ${(t['album'] as String?) ?? item.song.displayAlbum}',
                  style: const TextStyle(color: AppColors.textSecondaryDark, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: _isWriting
                      ? null
                      : () => _integrateRequests(
                            [
                              TagWriteRequest(
                                songId: item.song.id,
                                filePath: item.song.path,
                                title: t['title'] as String?,
                                artist: t['artist'] as String?,
                                album: t['album'] as String?,
                                genre: t['genre'] as String?,
                                year: t['year'] as int?,
                                trackNumber: t['track_number'] as int?,
                              ),
                            ],
                            'tags',
                          ),
                  child: Text('Embed', style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
                ),
              );
            },
          ),
        ),
        _IntegrateAllBar(
          label: 'Integrate All Tags (${_tagItems.length})',
          accent: accent,
          disabled: _isWriting,
          onPressed: () => _integrateRequests(
            _tagItems
                .map((e) => TagWriteRequest(
                      songId: e.song.id,
                      filePath: e.song.path,
                      title: e.tags['title'] as String?,
                      artist: e.tags['artist'] as String?,
                      album: e.tags['album'] as String?,
                      genre: e.tags['genre'] as String?,
                      year: e.tags['year'] as int?,
                      trackNumber: e.tags['track_number'] as int?,
                    ))
                .toList(),
            'tags',
          ),
        ),
      ],
    );
  }

  Widget _buildLyricsTab(Color accent) {
    if (_lyricsItems.isEmpty) {
      return const _EmptyState(message: 'No saved or edited lyrics found in app.');
    }
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(AppSpacing.base),
            itemCount: _lyricsItems.length,
            itemBuilder: (_, i) {
              final item = _lyricsItems[i];
              final offsetSec = item.offsetMs / 1000.0;
              final offsetLabel = item.offsetMs == 0
                  ? ''
                  : ' (${offsetSec > 0 ? '+' : ''}${offsetSec.toStringAsFixed(1)}s sync)';
              return ListTile(
                leading: ArtworkWidget(
                  id: item.song.albumId,
                  songId: item.song.id,
                  type: ArtworkType.ALBUM,
                  size: 44,
                  borderRadius: 8,
                ),
                title: Text(
                  item.song.displayTitle,
                  style: const TextStyle(color: AppColors.textPrimaryDark, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  item.isSynced
                      ? 'Synced LRC$offsetLabel · ${item.song.displayArtist}'
                      : 'Plain Lyrics · ${item.song.displayArtist}',
                  style: const TextStyle(color: AppColors.textSecondaryDark, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: _isWriting
                      ? null
                      : () => _integrateRequests(
                            [
                              TagWriteRequest(
                                songId: item.song.id,
                                filePath: item.song.path,
                                lyrics: item.lyrics,
                              ),
                            ],
                            'lyrics',
                            bakedLyricsToReset: [
                              (
                                song: item.song,
                                lyrics: item.lyrics,
                                offsetMs: item.offsetMs,
                              ),
                            ],
                          ),
                  child: Text('Embed', style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
                ),
              );
            },
          ),
        ),
        _IntegrateAllBar(
          label: 'Integrate All Lyrics (${_lyricsItems.length})',
          accent: accent,
          disabled: _isWriting,
          onPressed: () => _integrateRequests(
            _lyricsItems
                .map((e) => TagWriteRequest(
                      songId: e.song.id,
                      filePath: e.song.path,
                      lyrics: e.lyrics,
                    ))
                .toList(),
            'lyrics',
            bakedLyricsToReset: _lyricsItems
                .map((e) => (
                      song: e.song,
                      lyrics: e.lyrics,
                      offsetMs: e.offsetMs,
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          style: const TextStyle(color: AppColors.textSecondaryDark, fontSize: 13.5),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _IntegrateAllBar extends StatelessWidget {
  const _IntegrateAllBar({
    required this.label,
    required this.accent,
    required this.disabled,
    required this.onPressed,
  });

  final String label;
  final Color accent;
  final bool disabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.base, 8, AppSpacing.base, 16),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: disabled ? null : onPressed,
            icon: const Icon(Icons.file_upload_outlined, size: 18),
            label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
      ),
    );
  }
}
