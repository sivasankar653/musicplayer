import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/song_model.dart';
import '../../shared/widgets/artwork_widget.dart';
import '../../shared/widgets/song_tile.dart';
import '../../shared/providers/infrastructure_providers.dart';
import '../player/player_provider.dart';
import 'library_provider.dart';

import 'widgets/song_info_sheet.dart';
import 'widgets/song_metadata_editor_sheet.dart';
import '../lyrics/widgets/manual_lyrics_editor_sheet.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.initialTab, this.initialSort});
  final String? initialTab;
  final String? initialSort;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _tabs = const ['Songs', 'Albums', 'Artists', 'Genres', 'Folders'];

  int _tabNameToIndex(String? tab) {
    if (tab == null) return 0;
    switch (tab.toLowerCase()) {
      case 'albums':
      case 'album':
        return 1;
      case 'artists':
      case 'artist':
        return 2;
      case 'genres':
      case 'genre':
        return 3;
      case 'folders':
      case 'folder':
        return 4;
      case 'songs':
      case 'song':
      default:
        return 0;
    }
  }

  @override
  void initState() {
    super.initState();
    final initialIndex = _tabNameToIndex(widget.initialTab);
    _tabController = TabController(
      length: _tabs.length,
      vsync: this,
      initialIndex: initialIndex,
    );
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _applyInitialSort(widget.initialSort);
  }

  void _applyInitialSort(String? sort) {
    if (sort == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (sort == 'recent') {
        ref.read(librarySortByProvider.notifier).state =
            LibrarySortBy.recentlyAdded;
        ref.read(librarySortAscendingProvider.notifier).state = false;
      } else if (sort == 'most_played') {
        ref.read(librarySortByProvider.notifier).state =
            LibrarySortBy.mostPlayed;
        ref.read(librarySortAscendingProvider.notifier).state = false;
      }
    });
  }

  @override
  void didUpdateWidget(covariant LibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab && widget.initialTab != null) {
      final newIndex = _tabNameToIndex(widget.initialTab);
      if (_tabController.index != newIndex) {
        _tabController.animateTo(newIndex);
      }
    }
    if (widget.initialSort != oldWidget.initialSort &&
        widget.initialSort != null) {
      _applyInitialSort(widget.initialSort);
    }
  }

  void _showSortBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer(
        builder: (context, sheetRef, _) {
          final sortBy = sheetRef.watch(librarySortByProvider);
          final isAscending = sheetRef.watch(librarySortAscendingProvider);
          final accent = Theme.of(context).colorScheme.primary;

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.base,
                AppSpacing.md,
                AppSpacing.base,
                AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.darkBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.base),
                  Row(
                    children: [
                      const Text(
                        'Sort Order',
                        style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      _SortDirectionPill(
                        label: 'Asc',
                        icon: Icons.arrow_upward_rounded,
                        selected: isAscending,
                        accent: accent,
                        onTap: () => sheetRef
                            .read(librarySortAscendingProvider.notifier)
                            .state = true,
                      ),
                      const SizedBox(width: 8),
                      _SortDirectionPill(
                        label: 'Desc',
                        icon: Icons.arrow_downward_rounded,
                        selected: !isAscending,
                        accent: accent,
                        onTap: () => sheetRef
                            .read(librarySortAscendingProvider.notifier)
                            .state = false,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const Divider(color: AppColors.darkBorder, height: 1),
                  const SizedBox(height: AppSpacing.xs),
                  _SortOptionTile(
                    icon: Icons.schedule_rounded,
                    label: 'Recently Added',
                    selected: sortBy == LibrarySortBy.recentlyAdded,
                    accent: accent,
                    onTap: () {
                      final prev = sheetRef.read(librarySortByProvider);
                      sheetRef.read(librarySortByProvider.notifier).state =
                          LibrarySortBy.recentlyAdded;
                      if (prev != LibrarySortBy.recentlyAdded) {
                        sheetRef
                            .read(librarySortAscendingProvider.notifier)
                            .state = false;
                      }
                      Navigator.pop(ctx);
                    },
                  ),
                  _SortOptionTile(
                    icon: Icons.trending_up_rounded,
                    label: 'Most Played',
                    selected: sortBy == LibrarySortBy.mostPlayed,
                    accent: accent,
                    onTap: () {
                      final prev = sheetRef.read(librarySortByProvider);
                      sheetRef.read(librarySortByProvider.notifier).state =
                          LibrarySortBy.mostPlayed;
                      if (prev != LibrarySortBy.mostPlayed) {
                        sheetRef
                            .read(librarySortAscendingProvider.notifier)
                            .state = false;
                      }
                      Navigator.pop(ctx);
                    },
                  ),
                  _SortOptionTile(
                    icon: Icons.sort_by_alpha_rounded,
                    label: 'By Title',
                    selected: sortBy == LibrarySortBy.title,
                    accent: accent,
                    onTap: () {
                      final prev = sheetRef.read(librarySortByProvider);
                      sheetRef.read(librarySortByProvider.notifier).state =
                          LibrarySortBy.title;
                      if (prev != LibrarySortBy.title) {
                        sheetRef
                            .read(librarySortAscendingProvider.notifier)
                            .state = true;
                      }
                      Navigator.pop(ctx);
                    },
                  ),
                  _SortOptionTile(
                    icon: Icons.person_outline_rounded,
                    label: 'By Artist',
                    selected: sortBy == LibrarySortBy.artist,
                    accent: accent,
                    onTap: () {
                      final prev = sheetRef.read(librarySortByProvider);
                      sheetRef.read(librarySortByProvider.notifier).state =
                          LibrarySortBy.artist;
                      if (prev != LibrarySortBy.artist) {
                        sheetRef
                            .read(librarySortAscendingProvider.notifier)
                            .state = true;
                      }
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Header: Title & Search
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.base,
                AppSpacing.sm,
                AppSpacing.base,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  const Text(
                    'Library',
                    style: TextStyle(
                      color: AppColors.textPrimaryDark,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.textPrimaryDark,
                      size: 24,
                    ),
                    onPressed: () => context.go('/search'),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.filter_list_rounded,
                      color: ref.watch(librarySortByProvider) !=
                                  LibrarySortBy.title ||
                              !ref.watch(librarySortAscendingProvider)
                          ? Theme.of(context).colorScheme.primary
                          : AppColors.textPrimaryDark,
                      size: 24,
                    ),
                    tooltip: 'Sort & Filter',
                    onPressed: () => _showSortBottomSheet(context),
                  ),
                ],
              ),
            ),

            // Category Navigation Pills (Horizontally scrollable)
            Container(
              height: 38,
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: _tabs.length,
                separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final isSelected = _tabController.index == index;
                  return GestureDetector(
                    onTap: () {
                      _tabController.animateTo(index);
                      setState(() {});
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.brandPurple
                            : const Color(0xFF141420),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.brandPurple
                              : AppColors.darkBorder,
                          width: 1,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: AppColors.brandPurple.withAlpha(80),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Center(
                        child: Text(
                          _tabs[index],
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textSecondaryDark,
                            fontSize: 13,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const Divider(color: AppColors.darkBorder, height: 1),

            // Tab Content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _SongsTab(initialSort: widget.initialSort),
                  const _AlbumsTab(),
                  const _ArtistsTab(),
                  const _GenresTab(),
                  const _FoldersTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Songs Tab with Alphabetical Fast-Scroll Index ───────────────────────────

class _SongsTab extends ConsumerStatefulWidget {
  const _SongsTab({this.initialSort});
  final String? initialSort;

  @override
  ConsumerState<_SongsTab> createState() => _SongsTabState();
}

class _SongsTabState extends ConsumerState<_SongsTab> {
  final ScrollController _scrollController = ScrollController();
  String? _activeBubbleLetter;
  bool _isDraggingThumb = false;
  bool _isThumbVisible = false;
  double _scrollRatio = 0.0;
  Timer? _hideBubbleTimer;
  Timer? _hideThumbTimer;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.maxScrollExtent > 0) {
      final ratio = (_scrollController.offset /
              _scrollController.position.maxScrollExtent)
          .clamp(0.0, 1.0);
      if (!_isDraggingThumb && (ratio - _scrollRatio).abs() > 0.005) {
        setState(() {
          _scrollRatio = ratio;
          _isThumbVisible = true;
        });
      }
      _scheduleThumbHide();
    }
  }

  void _scheduleThumbHide() {
    _hideThumbTimer?.cancel();
    _hideThumbTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && !_isDraggingThumb) {
        setState(() => _isThumbVisible = false);
      }
    });
  }

  @override
  void dispose() {
    _hideBubbleTimer?.cancel();
    _hideThumbTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _hideBubble() {
    _hideBubbleTimer?.cancel();
    _hideBubbleTimer = Timer(const Duration(milliseconds: 100), () {
      if (mounted) {
        setState(() {
          _isDraggingThumb = false;
          _activeBubbleLetter = null;
        });
        _scheduleThumbHide();
      }
    });
  }

  void _updateScrollFromPointer(
    double localY,
    double trackHeight,
    double thumbHeight,
    List<ApexSong> sortedSongs,
  ) {
    _hideThumbTimer?.cancel();
    _hideBubbleTimer?.cancel();
    final usableHeight = trackHeight - thumbHeight;
    if (usableHeight <= 0) return;

    final ratio = ((localY - thumbHeight / 2) / usableHeight).clamp(0.0, 1.0);
    if (_scrollController.hasClients) {
      final targetOffset = ratio * _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(targetOffset);
    }

    final targetSongIdx = (ratio * (sortedSongs.length - 1))
        .round()
        .clamp(0, sortedSongs.length - 1);
    final title = sortedSongs[targetSongIdx].displayTitle.trim();
    final firstChar = title.isNotEmpty ? title[0].toUpperCase() : '#';
    final letter = RegExp(r'[A-Z]').hasMatch(firstChar) ? firstChar : '#';

    setState(() {
      _scrollRatio = ratio;
      _activeBubbleLetter = letter;
      _isDraggingThumb = true;
      _isThumbVisible = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final songsAsync = ref.watch(allSongsProvider);
    final currentSong = ref.watch(currentSongProvider);
    final sortBy = ref.watch(librarySortByProvider);
    final isAscending = ref.watch(librarySortAscendingProvider);
    final playCounts = ref.watch(playCountsProvider).asData?.value ?? const <int, int>{};

    return songsAsync.when(
      data: (songs) {
        if (songs.isEmpty) {
          return const Center(
            child: Text(
              'No songs found in local storage',
              style: TextStyle(color: AppColors.textSecondaryDark),
            ),
          );
        }

        // Sort songs based on active sort order and direction
        final sortedSongs = List<ApexSong>.from(songs);
        sortedSongs.sort((a, b) {
          int cmp;
          switch (sortBy) {
            case LibrarySortBy.recentlyAdded:
              cmp = a.dateAdded.compareTo(b.dateAdded);
              break;
            case LibrarySortBy.mostPlayed:
              final countA = playCounts[a.id] ?? 0;
              final countB = playCounts[b.id] ?? 0;
              cmp = countA.compareTo(countB);
              if (cmp == 0) {
                cmp = a.displayTitle
                    .toLowerCase()
                    .compareTo(b.displayTitle.toLowerCase());
                return cmp;
              }
              break;
            case LibrarySortBy.artist:
              cmp = a.displayArtist
                  .toLowerCase()
                  .compareTo(b.displayArtist.toLowerCase());
              if (cmp == 0) {
                cmp = a.displayTitle
                    .toLowerCase()
                    .compareTo(b.displayTitle.toLowerCase());
              }
              break;
            case LibrarySortBy.title:
              cmp = a.displayTitle
                  .toLowerCase()
                  .compareTo(b.displayTitle.toLowerCase());
              break;
          }
          return isAscending ? cmp : -cmp;
        });

        return Stack(
          children: [
            // Main Song List (Full width without carving separate space)
            NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollUpdateNotification) {
                  if (!_isThumbVisible) {
                    setState(() => _isThumbVisible = true);
                  }
                  _scheduleThumbHide();
                } else if (notification is ScrollEndNotification) {
                  _scheduleThumbHide();
                }
                return false;
              },
              child: RefreshIndicator(
                color: AppColors.brandPurple,
                backgroundColor: const Color(0xFF1B1B26),
                onRefresh: () async {
                  ref.read(libraryRepositoryProvider).clearCache();
                  ref.invalidate(allSongsProvider);
                  ref.invalidate(allAlbumsProvider);
                  ref.invalidate(allArtistsProvider);
                  ref.invalidate(allGenresProvider);
                  ref.invalidate(discoveredFoldersProvider);
                  await ref.read(allSongsProvider.future);
                },
                child: ListView.builder(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics()),
                  padding: const EdgeInsets.only(top: 8, bottom: 120),
                  itemCount: sortedSongs.length,
                  itemBuilder: (context, index) {
                    final song = sortedSongs[index];
                    return SongTile(
                      song: song,
                      isPlaying: currentSong?.id == song.id,
                      onTap: () => ref
                          .read(playerProvider.notifier)
                          .playSongs(sortedSongs, startIndex: index),
                      onMoreTap: () =>
                          _showSongOptions(context, ref, song, sortedSongs),
                    );
                  },
                ),
              ),
            ),

            // Pure Floating Fast-Scroll Overlay (Zero layout space occupied)
            Positioned(
              right: 0,
              top: 16,
              bottom: 90,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const thumbHeight = 38.0;
                  const thumbWidth = 14.0;
                  final trackHeight = constraints.maxHeight;
                  final usableHeight = trackHeight - thumbHeight;
                  final thumbTop =
                      (_scrollRatio * usableHeight).clamp(0.0, usableHeight);

                  return SizedBox(
                    width: 24,
                    height: trackHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Touch Detector (Right Edge Only)
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onVerticalDragDown: (details) =>
                                _updateScrollFromPointer(
                              details.localPosition.dy,
                              trackHeight,
                              thumbHeight,
                              sortedSongs,
                            ),
                            onVerticalDragUpdate: (details) =>
                                _updateScrollFromPointer(
                              details.localPosition.dy,
                              trackHeight,
                              thumbHeight,
                              sortedSongs,
                            ),
                            onVerticalDragEnd: (_) => _hideBubble(),
                            onVerticalDragCancel: () => _hideBubble(),
                            onTapDown: (details) =>
                                _updateScrollFromPointer(
                              details.localPosition.dy,
                              trackHeight,
                              thumbHeight,
                              sortedSongs,
                            ),
                            onTapUp: (_) => _hideBubble(),
                            onTapCancel: () => _hideBubble(),
                          ),
                        ),

                        // Popout Letter Bubble [ B ] (floating to left of edge)
                        Positioned(
                          right: thumbWidth + 10,
                          top: (thumbTop + (thumbHeight - 42) / 2)
                              .clamp(0.0, trackHeight - 42),
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 160),
                            curve: Curves.easeOutCubic,
                            opacity: (_isDraggingThumb &&
                                    _activeBubbleLetter != null)
                                ? 1.0
                                : 0.0,
                            child: Container(
                              width: 50,
                              height: 42,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E2836),
                                borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(21),
                                  right: Radius.circular(8),
                                ),
                                border: Border.all(
                                  color: AppColors.brandPurpleLight
                                      .withAlpha(90),
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(160),
                                    blurRadius: 14,
                                    offset: const Offset(-2, 4),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _activeBubbleLetter ?? '',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Floating Fast-Scroll Thumb (Sleek minimalist indicator)
                        Positioned(
                          right: 2,
                          top: thumbTop,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            opacity: (_isThumbVisible || _isDraggingThumb)
                                ? 1.0
                                : 0.0,
                            child: IgnorePointer(
                              child: Container(
                                width: 4.0,
                                height: thumbHeight,
                                decoration: BoxDecoration(
                                  color: _isDraggingThumb
                                      ? AppColors.brandPurple
                                      : Colors.white.withAlpha(120),
                                  borderRadius: BorderRadius.circular(2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withAlpha(100),
                                      blurRadius: 4,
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
                },
              ),
            ),
          ],
        );
      },
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.brandPurple),
      ),
      error: (e, _) => Center(
        child: Text(
          'Error loading library: $e',
          style: const TextStyle(color: AppColors.error),
        ),
      ),
    );
  }
}

void _showSongOptions(BuildContext context, WidgetRef ref,
    ApexSong song, List<ApexSong> allSongs) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF12121C),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _SongOptionsSheet(song: song),
  );
}

class _SongOptionsSheet extends ConsumerWidget {
  const _SongOptionsSheet({required this.song});
  final ApexSong song;

  void _showAddToPlaylistSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: const Color(0xFF141420),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer(
        builder: (context, sheetRef, _) {
          final playlistsAsync = sheetRef.watch(allPlaylistsProvider);
          final accent = Theme.of(context).colorScheme.primary;
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.textTertiaryDark.withAlpha(100),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Add to Playlist',
                    style: TextStyle(
                      color: AppColors.textPrimaryDark,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  playlistsAsync.when(
                    data: (playlists) {
                      if (playlists.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Center(
                            child: Text(
                              'No playlists yet. Create one in the Playlists tab.',
                              style: TextStyle(
                                color: AppColors.textSecondaryDark,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      }
                      return ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: playlists.length,
                          itemBuilder: (_, i) {
                            final pl = playlists[i];
                            return ListTile(
                              dense: true,
                              leading: Icon(Icons.queue_music_rounded,
                                  color: accent),
                              title: Text(
                                pl.name,
                                style: const TextStyle(
                                    color: AppColors.textPrimaryDark,
                                    fontSize: 14),
                              ),
                              onTap: () async {
                                await sheetRef
                                    .read(playlistDaoProvider)
                                    .addSongToPlaylist(pl.id, song.id);
                                sheetRef.invalidate(
                                    playlistSongsProvider(pl.id));
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                          'Added "${song.displayTitle}" to ${pl.name}'),
                                      backgroundColor: accent,
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                            );
                          },
                        ),
                      );
                    },
                    loading: () => Center(
                        child: CircularProgressIndicator(color: accent)),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorites = ref.watch(favoritesProvider).when(
        data: (s) => s, loading: () => <int>{}, error: (_, _) => <int>{});
    final isFavorite = favorites.contains(song.id);
    final isCurrentSong = ref.watch(currentSongProvider)?.id == song.id;
    final accent = Theme.of(context).colorScheme.primary;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.textTertiaryDark.withAlpha(110),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Compact Song Header + Favorite Heart
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  children: [
                    ArtworkWidget(
                      id: song.albumId,
                      songId: song.id,
                      type: ArtworkType.ALBUM,
                      size: 46,
                      borderRadius: 10,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.displayTitle,
                            style: const TextStyle(
                              color: AppColors.textPrimaryDark,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${song.displayArtist} · ${song.displayAlbum}',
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
                    IconButton(
                      icon: Icon(
                        isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: isFavorite
                            ? AppColors.brandPink
                            : AppColors.textSecondaryDark,
                      ),
                      onPressed: () {
                        ref.read(favoritesProvider.notifier).toggle(song.id);
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Group 1: Queue & Playlist
              _OptionGroup(
                children: [
                  if (!isCurrentSong)
                    _OptionRow(
                      icon: Icons.skip_next_rounded,
                      label: 'Play next',
                      onTap: () {
                        ref.read(playerProvider.notifier).playNext(song);
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content:
                                Text('Playing "${song.displayTitle}" next'),
                            backgroundColor: accent,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  if (!isCurrentSong)
                    _OptionRow(
                      icon: Icons.playlist_add_rounded,
                      label: 'Add to queue',
                      onTap: () {
                        ref.read(playerProvider.notifier).addToQueue(song);
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content:
                                Text('Added "${song.displayTitle}" to queue'),
                            backgroundColor: accent,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  _OptionRow(
                    icon: Icons.queue_music_rounded,
                    label: 'Add to playlist',
                    onTap: () {
                      Navigator.pop(context);
                      _showAddToPlaylistSheet(context, ref);
                    },
                  ),
                ],
              ),

              // Group 2: Navigation
              if (song.albumId > 0 || song.artistId > 0) ...[
                const SizedBox(height: 10),
                _OptionGroup(
                  children: [
                    if (song.albumId > 0)
                      _OptionRow(
                        icon: Icons.album_outlined,
                        label: 'Go to album',
                        onTap: () {
                          Navigator.pop(context);
                          context.push('/album/${song.albumId}');
                        },
                      ),
                    if (song.artistId > 0)
                      _OptionRow(
                        icon: Icons.person_outline_rounded,
                        label: 'Go to artist',
                        onTap: () {
                          Navigator.pop(context);
                          context.push('/artist/${song.artistId}');
                        },
                      ),
                  ],
                ),
              ],

              const SizedBox(height: 10),

              // Group 3: Editing
              _OptionGroup(
                children: [
                  _OptionRow(
                    icon: Icons.edit_outlined,
                    label: 'Edit song details',
                    onTap: () {
                      Navigator.pop(context);
                      SongMetadataEditorSheet.show(context, song);
                    },
                  ),
                  _OptionRow(
                    icon: Icons.lyrics_outlined,
                    label: 'Edit lyrics',
                    onTap: () {
                      Navigator.pop(context);
                      ManualLyricsEditorSheet.show(context, song);
                    },
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Group 4: Details
              _OptionGroup(
                children: [
                  _OptionRow(
                    icon: Icons.info_outline_rounded,
                    label: 'Details',
                    onTap: () {
                      Navigator.pop(context);
                      SongInfoSheet.show(context, song);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionGroup extends StatelessWidget {
  const _OptionGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.darkBorder, width: 0.6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              const Divider(
                color: AppColors.darkBorder,
                height: 1,
                indent: 48,
              ),
          ],
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.textPrimaryDark),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.textPrimaryDark,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Albums Tab ───────────────────────────────────────────────────────────────

class _AlbumsTab extends ConsumerWidget {
  const _AlbumsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(allAlbumsProvider).when(
      data: (albums) {
        if (albums.isEmpty) {
          return const Center(
            child: Text('No albums found',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          );
        }
        return RefreshIndicator(
          color: AppColors.brandPurple,
          backgroundColor: const Color(0xFF1B1B26),
          onRefresh: () async {
            ref.read(libraryRepositoryProvider).clearCache();
            ref.invalidate(allAlbumsProvider);
            await ref.read(allAlbumsProvider.future);
          },
          child: GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.all(AppSpacing.base),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio: 0.78,
            ),
            itemCount: albums.length,
            itemBuilder: (context, index) => _AlbumCard(album: albums[index]),
          ),
        );
      },
      loading: () =>
          const Center(child: CircularProgressIndicator(color: AppColors.brandPurple)),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album});
  final ApexAlbum album;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/album/${album.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ArtworkWidget(
                id: album.id,
                type: ArtworkType.ALBUM,
                size: double.infinity,
                borderRadius: 12,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            album.displayName,
            style: const TextStyle(
              color: AppColors.textPrimaryDark,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${album.displayArtist} · ${album.songCount} songs',
            style: const TextStyle(
              color: AppColors.textTertiaryDark,
              fontSize: 11,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ─── Artists Tab ──────────────────────────────────────────────────────────────

class _ArtistsTab extends ConsumerWidget {
  const _ArtistsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(allArtistsProvider).when(
      data: (artists) {
        if (artists.isEmpty) {
          return const Center(
            child: Text('No artists found',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          );
        }
        return RefreshIndicator(
          color: AppColors.brandPurple,
          backgroundColor: const Color(0xFF1B1B26),
          onRefresh: () async {
            ref.read(libraryRepositoryProvider).clearCache();
            ref.invalidate(allArtistsProvider);
            await ref.read(allArtistsProvider.future);
          },
          child: GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.all(AppSpacing.base),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio: 0.85,
            ),
            itemCount: artists.length,
            itemBuilder: (context, index) => _ArtistCard(artist: artists[index]),
          ),
        );
      },
      loading: () =>
          const Center(child: CircularProgressIndicator(color: AppColors.brandPurple)),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _ArtistCard extends StatelessWidget {
  const _ArtistCard({required this.artist});
  final ApexArtist artist;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/artist/${artist.id}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppColors.brandPurple.withAlpha(60),
                  AppColors.darkCard,
                ],
              ),
              border: Border.all(
                  color: AppColors.brandPurple.withAlpha(40), width: 1),
            ),
            child: ClipOval(
              child: ArtworkWidget(
                id: artist.id,
                type: ArtworkType.ARTIST,
                size: 120,
                borderRadius: 60,
                placeholder: Icon(
                  Icons.person_rounded,
                  size: 48,
                  color: AppColors.brandPurple.withAlpha(150),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            artist.displayName,
            style: const TextStyle(
              color: AppColors.textPrimaryDark,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          Text(
            '${artist.songCount} songs',
            style: const TextStyle(
              color: AppColors.textTertiaryDark,
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─── Genres Tab ───────────────────────────────────────────────────────────────

class _GenresTab extends ConsumerWidget {
  const _GenresTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(allGenresProvider).when(
      data: (genres) {
        if (genres.isEmpty) {
          return const Center(
            child: Text('No genres found',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          );
        }
        return RefreshIndicator(
          color: AppColors.brandPurple,
          backgroundColor: const Color(0xFF1B1B26),
          onRefresh: () async {
            ref.read(libraryRepositoryProvider).clearCache();
            ref.invalidate(allGenresProvider);
            await ref.read(allGenresProvider.future);
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: genres.length,
            itemBuilder: (context, index) {
            final genre = genres[index];
            return ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.darkCard,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.album_rounded,
                    color: AppColors.brandPurple),
              ),
              title: Text(genre.name,
                  style:
                      const TextStyle(color: AppColors.textPrimaryDark)),
              subtitle: Text('${genre.songCount} songs',
                  style:
                      const TextStyle(color: AppColors.textSecondaryDark)),
              trailing: const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textTertiaryDark),
            );
          },
        ),
      );
    },
      loading: () =>
          const Center(child: CircularProgressIndicator(color: AppColors.brandPurple)),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

// ─── Folders Tab ──────────────────────────────────────────────────────────────

class _FoldersTab extends ConsumerWidget {
  const _FoldersTab();

  String _extractFolderName(String path) {
    if (path.isEmpty) return 'Music';
    final clean = path.replaceAll('\\', '/');
    final parts = clean.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      final parent = parts[parts.length - 2];
      if (parent != '0' && parent != 'emulated' && parent != 'media') {
        return parent;
      }
    }
    return 'Music';
  }

  void _showFolderSongsSheet(
    BuildContext context,
    WidgetRef ref,
    String folderName,
    List<ApexSong> songs,
  ) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF13131E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.45,
          maxChildSize: 0.95,
          expand: false,
          builder: (sheetCtx, scrollCtrl) {
            final currentSong = ref.watch(currentSongProvider);
            return Column(
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.brandCyan.withAlpha(30),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.folder_rounded,
                          color: AppColors.brandCyan,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              folderName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${songs.length} ${songs.length == 1 ? 'song' : 'songs'}',
                              style: const TextStyle(
                                color: AppColors.textSecondaryDark,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.brandPurple,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        label: const Text('Play All'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          ref
                              .read(playerProvider.notifier)
                              .playSongs(songs, startIndex: 0);
                        },
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Hide this folder from scanning',
                        icon: const Icon(Icons.folder_off_outlined,
                            color: AppColors.textSecondaryDark, size: 22),
                        onPressed: () async {
                          final dirPath = songs.isNotEmpty
                              ? songs.first.path.replaceAll('\\', '/')
                              : '';
                          final folderDir = dirPath.isNotEmpty && dirPath.contains('/')
                              ? dirPath.substring(0, dirPath.lastIndexOf('/'))
                              : folderName;

                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              backgroundColor: const Color(0xFF1B1B26),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18)),
                              title: const Text('Hide Folder from Scanning?',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold)),
                              content: Text(
                                'Songs in "$folderName" will be excluded from scanning and won\'t show in your library.\n\nYou can unhide it anytime in Settings > Library > Manage Excluded Folders.',
                                style: const TextStyle(
                                    color: AppColors.textSecondaryDark,
                                    fontSize: 13.5,
                                    height: 1.4),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, false),
                                  child: const Text('Cancel',
                                      style: TextStyle(
                                          color: AppColors.textSecondaryDark)),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.brandPurple,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: const Text('Hide Folder'),
                                ),
                              ],
                            ),
                          );

                          if (confirm == true) {
                            await ref
                                .read(excludedFoldersProvider.notifier)
                                .excludeFolder(
                                  folderDir,
                                  folderName: folderName,
                                );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      'Folder "$folderName" hidden from scanning'),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: AppColors.darkCard,
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(color: AppColors.darkBorder, height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.only(top: 8, bottom: 24),
                    itemCount: songs.length,
                    itemBuilder: (c, idx) {
                      final song = songs[idx];
                      return SongTile(
                        song: song,
                        isPlaying: currentSong?.id == song.id,
                        onTap: () {
                          Navigator.pop(ctx);
                          ref
                              .read(playerProvider.notifier)
                              .playSongs(songs, startIndex: idx);
                        },
                        onMoreTap: () =>
                            _showSongOptions(context, ref, song, songs),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(allSongsProvider).when(
      data: (songs) {
        if (songs.isEmpty) {
          return const Center(
            child: Text('No folders found',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          );
        }

        final folderMap = <String, List<ApexSong>>{};
        for (final song in songs) {
          final folderName = _extractFolderName(song.path);
          folderMap.putIfAbsent(folderName, () => []).add(song);
        }

        final entries = folderMap.entries.toList()
          ..sort((a, b) =>
              a.key.toLowerCase().compareTo(b.key.toLowerCase()));

        return RefreshIndicator(
          color: AppColors.brandPurple,
          backgroundColor: const Color(0xFF1B1B26),
          onRefresh: () async {
            ref.read(libraryRepositoryProvider).clearCache();
            ref.invalidate(allSongsProvider);
            await ref.read(allSongsProvider.future);
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            itemCount: entries.length,
            itemBuilder: (context, index) {
            final entry = entries[index];
            final folderName = entry.key;
            final count = entry.value.length;
            return ListTile(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.darkCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.darkBorder, width: 0.5),
                ),
                child: const Icon(Icons.folder_rounded,
                    color: AppColors.brandCyan, size: 24),
              ),
              title: Text(
                folderName,
                style: const TextStyle(
                  color: AppColors.textPrimaryDark,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '$count ${count == 1 ? 'song' : 'songs'}',
                style: const TextStyle(
                    color: AppColors.textSecondaryDark, fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textTertiaryDark),
              onTap: () => _showFolderSongsSheet(
                  context, ref, folderName, entry.value),
            );
          },
        ),
      );
    },
      loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.brandPurple)),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _SortDirectionPill extends StatelessWidget {
  const _SortDirectionPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent : const Color(0xFF1A1A28),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? accent : AppColors.darkBorder,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : AppColors.textSecondaryDark,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.textSecondaryDark,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SortOptionTile extends StatelessWidget {
  const _SortOptionTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      leading: Icon(
        icon,
        color: selected ? accent : AppColors.textSecondaryDark,
      ),
      title: Text(
        label,
        style: TextStyle(
          color: selected ? accent : AppColors.textPrimaryDark,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          fontSize: 15,
        ),
      ),
      trailing: selected
          ? Icon(Icons.check_rounded, color: accent, size: 20)
          : null,
      onTap: onTap,
    );
  }
}
