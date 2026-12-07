import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../audio/audio_handler.dart' show ApexRepeatMode;
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/extensions/duration_ext.dart';
import '../../data/models/song_model.dart';
import '../../data/repositories/custom_artwork_store.dart';
import '../../shared/widgets/artwork_widget.dart';
import '../lyrics/widgets/lyrics_card_view.dart';
import '../lyrics/widgets/manual_lyrics_dialog.dart';
import '../lyrics/widgets/manual_lyrics_editor_sheet.dart';
import '../lyrics/providers/lyrics_state_provider.dart';
import '../library/widgets/song_info_sheet.dart';
import '../library/widgets/song_metadata_editor_sheet.dart';
import '../../shared/providers/theme_provider.dart';
import 'providers/artwork_palette_provider.dart';
import 'widgets/animated_fluid_gradient.dart';
import '../visualizer/visualizer_screen.dart';
import 'player_provider.dart';

class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({
    super.key,
    this.onCollapse,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
  });
  final VoidCallback? onCollapse;
  final ValueChanged<DragUpdateDetails>? onVerticalDragUpdate;
  final ValueChanged<DragEndDetails>? onVerticalDragEnd;

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen>
    with TickerProviderStateMixin {
  late AnimationController _bgController;
  bool _showLyrics = false;
  bool _showVisualizer = false;

  @override
  void initState() {
    super.initState();
    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    );
  }

  @override
  void dispose() {
    _bgController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playbackAsync = ref.watch(playbackStateProvider);
    final positionAsync = ref.watch(positionProvider);
    final favoritesAsync = ref.watch(favoritesProvider);
    final themeState = ref.watch(themeProvider);

    return playbackAsync.when(
      data: (playback) {
        final song = playback.song;
        if (song == null) {
          return const Scaffold(
            backgroundColor: AppColors.darkBg,
            body: Center(
              child: Text('Nothing playing',
                  style: TextStyle(color: AppColors.textSecondaryDark)),
            ),
          );
        }

        final position = positionAsync.when(
          data: (d) => d,
          loading: () => Duration.zero,
          error: (_, _) => Duration.zero,
        );
        final favorites = favoritesAsync.when(
            data: (s) => s,
            loading: () => <int>{},
            error: (_, _) => <int>{});
        final isFavorite = favorites.contains(song.id);
        final isPlaying = playback.isPlaying;
        final size = MediaQuery.of(context).size;

        // Drive slowly moving background gradient when playing
        if (isPlaying && themeState.animationsEnabled) {
          if (!_bgController.isAnimating) _bgController.repeat();
        } else {
          if (_bgController.isAnimating) _bgController.stop();
        }

        final hasCustomArt =
            CustomArtworkStore.instance.getPath(songId: song.id) != null;
        final paletteId = hasCustomArt
            ? song.id
            : (song.albumId > 0 ? song.albumId : song.id);
        final paletteAsync = ref.watch(artworkPaletteProvider(paletteId));
        final rawPalette =
            paletteAsync.asData?.value ?? ArtworkPalette.defaultPalette;
        final palette = rawPalette.isDefault
            ? ArtworkPalette.fromAccent(themeState.accentColor)
            : rawPalette;

        void toggleVisualizer() {
          setState(() {
            _showVisualizer = !_showVisualizer;
            if (_showVisualizer) {
              _showLyrics = false;
            }
          });
        }

        final body = AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: AppColors.darkBg,
            body: Stack(
              children: [
                // Smoothly animated switch between moving gradient and full-screen active visualizer
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 420),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _showVisualizer
                        ? const KeyedSubtree(
                            key: ValueKey('visualizer_bg'),
                            child: VisualizerScreen(embeddedMode: true),
                          )
                        : KeyedSubtree(
                            key: const ValueKey('gradient_bg'),
                            child: MovingGradientBackground(
                              palette: palette,
                              animation: _bgController,
                            ),
                          ),
                  ),
                ),

                // Main content
                SafeArea(
                  child: Column(
                    children: [
                      _TopBar(
                        song: song,
                        onCollapse: widget.onCollapse,
                        onVerticalDragUpdate: widget.onVerticalDragUpdate,
                        onVerticalDragEnd: widget.onVerticalDragEnd,
                        isShowingLyrics: _showLyrics,
                        isVisualizerActive: _showVisualizer,
                        onToggleLyrics: _showVisualizer
                            ? null
                            : () => setState(() => _showLyrics = !_showLyrics),
                      ),

                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 350),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: _showVisualizer
                              ? Column(
                                  key: const ValueKey('visualizer_fg'),
                                  children: [
                                    const Expanded(
                                      child: IgnorePointer(
                                        child: SizedBox.expand(),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(
                                          top: AppSpacing.md),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: AppSpacing.xl,
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      MarqueeTitleText(
                                                        text: song.displayTitle,
                                                        style: const TextStyle(
                                                          color: AppColors
                                                              .textPrimaryDark,
                                                          fontSize: 20,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          letterSpacing: -0.4,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        song.displayArtist,
                                                        style: const TextStyle(
                                                          color: AppColors
                                                              .textSecondaryDark,
                                                          fontSize: 14,
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(
                                                    width: AppSpacing.sm),
                                                _FavoriteButton(
                                                  isFavorite: isFavorite,
                                                  onTap: () => ref
                                                      .read(favoritesProvider
                                                          .notifier)
                                                      .toggle(song.id),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: AppSpacing.md),
                                          _ProgressSection(
                                            position: position,
                                            duration: playback.duration,
                                          ),
                                          const SizedBox(height: AppSpacing.md),
                                          _ControlsSection(
                                            isPlaying: isPlaying,
                                            buffering: playback.buffering,
                                            repeatMode: playback.repeatMode,
                                            shuffleEnabled:
                                                playback.shuffleEnabled,
                                          ),
                                          const SizedBox(height: AppSpacing.md),
                                          _BottomActions(
                                            song: song,
                                            isShowingLyrics: false,
                                            onToggleLyrics: null,
                                            isShowingVisualizer: true,
                                            onToggleVisualizer:
                                                toggleVisualizer,
                                          ),
                                          const SizedBox(height: AppSpacing.lg),
                                        ],
                                      ),
                                    ),
                                  ],
                                )
                              : SingleChildScrollView(
                                  key: const ValueKey('normal_fg'),
                                  clipBehavior: Clip.none,
                                  physics: const BouncingScrollPhysics(),
                          child: Column(
                            children: [
                              SizedBox(height: size.height * 0.02),

                              // Interactive Artwork Carousel / Lyrics View 3D Flip Card
                              SizedBox(
                                height: (size.width * 0.78) + 16,
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 450),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, animation) {
                                    final rotate = Tween<double>(
                                            begin: math.pi, end: 0.0)
                                        .animate(animation);
                                    return AnimatedBuilder(
                                      animation: rotate,
                                      builder: (context, child) {
                                        final isUnder = (child!.key !=
                                            ValueKey(_showLyrics));
                                        final value = isUnder
                                            ? math.min(
                                                rotate.value, math.pi / 2)
                                            : rotate.value;
                                        return Transform(
                                          transform: Matrix4.rotationY(value)
                                            ..setEntry(3, 2, 0.0015),
                                          alignment: Alignment.center,
                                          child: child,
                                        );
                                      },
                                      child: child,
                                    );
                                  },
                                  child: _showLyrics
                                      ? LyricsCardView(
                                          key: const ValueKey(true),
                                          song: song,
                                          height: (size.width * 0.78) + 16,
                                          onTapFlipBack: () => setState(
                                              () => _showLyrics = false),
                                        )
                                      : _ArtworkCarousel(
                                          key: const ValueKey(false),
                                          currentSong: song,
                                          queue: playback.queue,
                                          currentIndex: playback.queueIndex,
                                          isPlaying: isPlaying,
                                          glowColor: palette.primary,
                                          onTapCenter: () => setState(
                                              () => _showLyrics = true),
                                        ),
                                ),
                              ),

                              SizedBox(height: size.height * 0.03),

                              // Song info + favorite
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xl,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          MarqueeTitleText(
                                            text: song.displayTitle,
                                            style: const TextStyle(
                                              color: AppColors.textPrimaryDark,
                                              fontSize: 22,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.5,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            song.displayArtist,
                                            style: const TextStyle(
                                              color:
                                                  AppColors.textSecondaryDark,
                                              fontSize: 15,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    _FavoriteButton(
                                      isFavorite: isFavorite,
                                      onTap: () => ref
                                          .read(favoritesProvider.notifier)
                                          .toggle(song.id),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: AppSpacing.xl),

                              // Progress
                              _ProgressSection(
                                position: position,
                                duration: playback.duration,
                              ),

                              const SizedBox(height: AppSpacing.xl),

                              // Controls
                              _ControlsSection(
                                isPlaying: isPlaying,
                                buffering: playback.buffering,
                                repeatMode: playback.repeatMode,
                                shuffleEnabled: playback.shuffleEnabled,
                              ),

                              const SizedBox(height: AppSpacing.xl),

                              // Bottom actions
                              _BottomActions(
                                song: song,
                                isShowingLyrics: _showLyrics,
                                onToggleLyrics: () =>
                                    setState(() => _showLyrics = !_showLyrics),
                                isShowingVisualizer: _showVisualizer,
                                onToggleVisualizer: toggleVisualizer,
                              ),

                              const SizedBox(height: AppSpacing.xxl),
                            ],
                          ),
                        ),
                      ),
                    ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_showLyrics) {
              setState(() => _showLyrics = false);
              return;
            }
            if (_showVisualizer) {
              setState(() => _showVisualizer = false);
              return;
            }
            if (widget.onCollapse != null) {
              widget.onCollapse!();
            } else if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/home');
            }
          },
          child: body,
        );
      },
      loading: () => Scaffold(
        backgroundColor: AppColors.darkBg,
        body: Center(
          child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary),
        ),
      ),
      error: (_, _) => const Scaffold(
        backgroundColor: AppColors.darkBg,
        body: Center(
          child: Text('Playback error',
              style: TextStyle(color: AppColors.textSecondaryDark)),
        ),
      ),
    );
  }
}

// ─── Top bar ──────────────────────────────────────────────────────────────────

class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.song,
    this.onCollapse,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.isShowingLyrics = false,
    this.isVisualizerActive = false,
    this.onToggleLyrics,
  });

  final ApexSong song;
  final VoidCallback? onCollapse;
  final ValueChanged<DragUpdateDetails>? onVerticalDragUpdate;
  final ValueChanged<DragEndDetails>? onVerticalDragEnd;
  final bool isShowingLyrics;
  final bool isVisualizerActive;
  final VoidCallback? onToggleLyrics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: onVerticalDragUpdate,
      onVerticalDragEnd: onVerticalDragEnd ??
          (details) {
            if ((details.primaryVelocity ?? 0) > 150) {
              if (onCollapse != null) {
                onCollapse!();
              } else if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
              }
            }
          },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 5,
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            decoration: BoxDecoration(
              color: AppColors.textTertiaryDark.withAlpha(120),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.base,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 32,
                  color: AppColors.textPrimaryDark,
                ),
                onPressed: () {
                  if (onCollapse != null) {
                    onCollapse!();
                  } else if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  } else {
                    context.go('/home');
                  }
                },
              ),
              const Expanded(
                child: Text(
                  'NOW PLAYING',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textTertiaryDark,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  isShowingLyrics
                      ? Icons.image_rounded
                      : Icons.lyrics_rounded,
                  color: isVisualizerActive
                      ? AppColors.textTertiaryDark.withAlpha(80)
                      : (isShowingLyrics
                          ? AppColors.brandPink
                          : AppColors.textPrimaryDark),
                ),
                tooltip: isVisualizerActive
                    ? 'Lyrics disabled while visualizer is active'
                    : (isShowingLyrics ? 'View Artwork' : 'View Lyrics'),
                onPressed: isVisualizerActive ? null : onToggleLyrics,
              ),
              IconButton(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppColors.textPrimaryDark,
                ),
                onPressed: () => _showMoreOptions(context, ref),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  }

  void _showMoreOptions(BuildContext context, WidgetRef ref) {
    final accent = Theme.of(context).colorScheme.primary;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141420),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.82,
          ),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(top: 6, bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.info_outline_rounded,
                      color: accent),
                  title: const Text('Song Info',
                      style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontWeight: FontWeight.w600)),
                  onTap: () {
                    Navigator.pop(ctx);
                    SongInfoSheet.show(context, song);
                  },
                ),
                ListTile(
                  leading: Icon(Icons.edit_rounded,
                      color: accent),
                  title: const Text('Edit Song Details',
                      style: TextStyle(color: AppColors.textPrimaryDark)),
                  onTap: () {
                    Navigator.pop(ctx);
                    SongMetadataEditorSheet.show(context, song);
                  },
                ),
                const Divider(color: AppColors.darkBorder, height: 1),
                ListTile(
                  leading: Icon(Icons.search_rounded,
                      color: accent),
                  title: const Text('Search Lyrics Online',
                      style: TextStyle(color: AppColors.textPrimaryDark)),
                  onTap: () {
                    Navigator.pop(ctx);
                    ManualLyricsDialog.show(context, song);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.edit_note_rounded,
                      color: AppColors.brandCyan),
                  title: const Text('Add / Edit Lyrics Manually',
                      style: TextStyle(color: AppColors.textPrimaryDark)),
                  onTap: () {
                    Navigator.pop(ctx);
                    ManualLyricsEditorSheet.show(context, song);
                  },
                ),
                ListTile(
                  leading: Icon(Icons.tune_rounded,
                      color: accent),
                  title: const Text('Adjust Lyrics Timing',
                      style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontWeight: FontWeight.w600)),
                  subtitle: const Text(
                      'Delay or advance lyrics sync for this song',
                      style: TextStyle(
                          color: AppColors.textTertiaryDark, fontSize: 12)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showLyricsTimingModal(context, ref, song);
                  },
                ),
                const Divider(color: AppColors.darkBorder, height: 1),
                Consumer(
                  builder: (context, menuRef, _) {
                    final activeSpeed = menuRef.watch(playbackSpeedProvider);
                    final sleepRemaining = menuRef.watch(sleepTimerProvider);
                    String? sleepText;
                    if (sleepRemaining != null) {
                      final mins = sleepRemaining.inMinutes;
                      final secs = (sleepRemaining.inSeconds % 60)
                          .toString()
                          .padLeft(2, '0');
                      sleepText = 'Pausing in $mins:$secs';
                    }

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          leading: Icon(Icons.speed_rounded, color: accent),
                          title: const Text('Playback Speed',
                              style:
                                  TextStyle(color: AppColors.textPrimaryDark)),
                          subtitle: Text(
                            'Active: ${activeSpeed.toStringAsFixed(2)}x',
                            style: TextStyle(
                              color: activeSpeed != 1.0
                                  ? accent
                                  : AppColors.textTertiaryDark,
                              fontSize: 12,
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _showPlaybackSpeedModal(context, ref);
                          },
                        ),
                        ListTile(
                          leading: Icon(
                            sleepRemaining != null
                                ? Icons.timer_rounded
                                : Icons.timer_outlined,
                            color: accent,
                          ),
                          title: const Text('Sleep Timer',
                              style:
                                  TextStyle(color: AppColors.textPrimaryDark)),
                          subtitle: Text(
                            sleepText ?? 'Auto-pause playback after a set time',
                            style: TextStyle(
                              color: sleepRemaining != null
                                  ? accent
                                  : AppColors.textTertiaryDark,
                              fontSize: 12,
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _showSleepTimerModal(context, ref);
                          },
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showLyricsTimingModal(
      BuildContext context, WidgetRef ref, ApexSong song) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161426),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final lyricsState = ref.watch(lyricsProvider);
            final currentOffset = lyricsState.timeOffset;
            final offsetSeconds =
                (currentOffset.inMilliseconds / 1000.0);

            String statusLabel;
            if (offsetSeconds > 0.05) {
              statusLabel = '+${offsetSeconds.toStringAsFixed(1)}s (Delayed)';
            } else if (offsetSeconds < -0.05) {
              statusLabel = '${offsetSeconds.toStringAsFixed(1)}s (Advanced)';
            } else {
              statusLabel = '0.0s (In Sync)';
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(50),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Adjust Lyrics Timing',
                    style: TextStyle(
                      color: AppColors.textPrimaryDark,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondaryDark,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Offset indicator badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withAlpha(35),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary.withAlpha(120),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Quick Nudge Buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildNudgeButton(
                        context: context,
                        label: '-0.5s',
                        onTap: () {
                          final newOffset = currentOffset -
                              const Duration(milliseconds: 500);
                          ref
                              .read(lyricsProvider.notifier)
                              .setTimingOffset(newOffset);
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildNudgeButton(
                        context: context,
                        label: '-0.1s',
                        onTap: () {
                          final newOffset = currentOffset -
                              const Duration(milliseconds: 100);
                          ref
                              .read(lyricsProvider.notifier)
                              .setTimingOffset(newOffset);
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildNudgeButton(
                        context: context,
                        label: 'Reset',
                        isPrimary: true,
                        onTap: () {
                          ref
                              .read(lyricsProvider.notifier)
                              .setTimingOffset(Duration.zero);
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildNudgeButton(
                        context: context,
                        label: '+0.1s',
                        onTap: () {
                          final newOffset = currentOffset +
                              const Duration(milliseconds: 100);
                          ref
                              .read(lyricsProvider.notifier)
                              .setTimingOffset(newOffset);
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildNudgeButton(
                        context: context,
                        label: '+0.5s',
                        onTap: () {
                          final newOffset = currentOffset +
                              const Duration(milliseconds: 500);
                          ref
                              .read(lyricsProvider.notifier)
                              .setTimingOffset(newOffset);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  // Explanation hint
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      '• Tap Delay (+) if lyrics appear before the vocals.\n• Tap Advance (-) if lyrics appear after the vocals.',
                      style: TextStyle(
                        color: AppColors.textTertiaryDark,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildNudgeButton({
    required BuildContext context,
    required String label,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isPrimary
                ? Theme.of(context).colorScheme.primary
                : Colors.white.withAlpha(15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isPrimary
                  ? Theme.of(context).colorScheme.primary
                  : Colors.white.withAlpha(30),
              width: 0.8,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isPrimary ? Colors.white : AppColors.textPrimaryDark,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  void _showPlaybackSpeedModal(BuildContext context, WidgetRef ref) {
    final accent = Theme.of(context).colorScheme.primary;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161426),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer(
        builder: (context, sheetRef, _) {
          final speed = sheetRef.watch(playbackSpeedProvider);
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(50),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Playback Speed',
                        style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: accent.withAlpha(35),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: accent.withAlpha(90)),
                        ),
                        child: Text(
                          '${speed.toStringAsFixed(2)}x',
                          style: TextStyle(
                            color: accent,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: accent,
                      inactiveTrackColor: Colors.white.withAlpha(25),
                      thumbColor: Colors.white,
                      overlayColor: accent.withAlpha(40),
                      trackHeight: 4,
                    ),
                    child: Slider(
                      value: speed.clamp(0.5, 2.0),
                      min: 0.5,
                      max: 2.0,
                      divisions: 30,
                      onChanged: (val) {
                        sheetRef.read(playerProvider.notifier).setSpeed(val);
                      },
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('0.50x',
                            style: TextStyle(
                                color: AppColors.textTertiaryDark,
                                fontSize: 12)),
                        Text('1.00x (Normal)',
                            style: TextStyle(
                                color: AppColors.textTertiaryDark,
                                fontSize: 12)),
                        Text('2.00x',
                            style: TextStyle(
                                color: AppColors.textTertiaryDark,
                                fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (speed != 1.0)
                    TextButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        sheetRef.read(playerProvider.notifier).setSpeed(1.0);
                      },
                      icon: Icon(Icons.refresh_rounded, size: 18, color: accent),
                      label: Text(
                        'Reset to 1.00x',
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showSleepTimerModal(BuildContext context, WidgetRef ref) {
    final accent = Theme.of(context).colorScheme.primary;
    double selectedMinutes = 30.0;
    const presets = [10, 15, 30, 45, 60];

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161426),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Consumer(
          builder: (context, sheetRef, _) {
            final remaining = sheetRef.watch(sleepTimerProvider);
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(50),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Sleep Timer',
                          style: TextStyle(
                            color: AppColors.textPrimaryDark,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (remaining != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: accent.withAlpha(35),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: accent.withAlpha(90)),
                            ),
                            child: Text(
                              '${remaining.inMinutes}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}',
                              style: TextStyle(
                                color: accent,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: presets.map((mins) {
                        final isSelected = selectedMinutes.round() == mins;
                        return ChoiceChip(
                          label: Text('$mins min'),
                          selected: isSelected,
                          selectedColor: accent.withAlpha(45),
                          backgroundColor: Colors.white.withAlpha(15),
                          side: BorderSide(
                            color: isSelected ? accent : AppColors.darkBorder,
                          ),
                          labelStyle: TextStyle(
                            color: isSelected ? accent : AppColors.textPrimaryDark,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                          onSelected: (_) {
                            setModalState(() => selectedMinutes = mins.toDouble());
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    SliderTheme(
                      data: SliderThemeData(
                        activeTrackColor: accent,
                        inactiveTrackColor: Colors.white.withAlpha(25),
                        thumbColor: Colors.white,
                        trackHeight: 4,
                      ),
                      child: Slider(
                        value: selectedMinutes,
                        min: 5,
                        max: 120,
                        divisions: 23,
                        onChanged: (v) => setModalState(() => selectedMinutes = v),
                      ),
                    ),
                    Text(
                      'Pause playback in ${selectedMinutes.round()} minutes',
                      style: const TextStyle(
                        color: AppColors.textSecondaryDark,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        if (remaining != null) ...[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                sheetRef
                                    .read(sleepTimerProvider.notifier)
                                    .cancel();
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Sleep timer cancelled'),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textPrimaryDark,
                                side: const BorderSide(color: AppColors.darkBorder),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14)),
                                padding: const EdgeInsets.symmetric(vertical: 13),
                              ),
                              child: const Text('Cancel Timer'),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              final mins = selectedMinutes.round();
                              sheetRef
                                  .read(sleepTimerProvider.notifier)
                                  .start(Duration(minutes: mins));
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      'Sleep timer set for $mins minutes'),
                                  backgroundColor: accent,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            child: Text(
                              remaining != null ? 'Update Timer' : 'Start Timer',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ─── Artwork carousel ────────────────────────────────────────────────────────
class _ArtworkCarousel extends ConsumerStatefulWidget {
  const _ArtworkCarousel({
    super.key,
    required this.currentSong,
    required this.queue,
    required this.currentIndex,
    required this.isPlaying,
    required this.glowColor,
    this.onTapCenter,
  });

  final ApexSong currentSong;
  final List<ApexSong> queue;
  final int currentIndex;
  final bool isPlaying;
  final Color glowColor;
  final VoidCallback? onTapCenter;

  @override
  ConsumerState<_ArtworkCarousel> createState() => _ArtworkCarouselState();
}

class _ArtworkCarouselState extends ConsumerState<_ArtworkCarousel> {
  late PageController _pageController;
  int _lastIndex = 0;
  bool _isUserDragging = false;

  @override
  void initState() {
    super.initState();
    _lastIndex = widget.currentIndex.clamp(
      0,
      math.max(0, widget.queue.length - 1),
    );
    _pageController = PageController(
      viewportFraction: 0.82,
      initialPage: _lastIndex,
    );
  }

  @override
  void didUpdateWidget(covariant _ArtworkCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isUserDragging &&
        widget.currentIndex != _lastIndex &&
        widget.currentIndex >= 0 &&
        widget.currentIndex < widget.queue.length) {
      _lastIndex = widget.currentIndex;
      if (_pageController.hasClients) {
        final currentPage = _pageController.page?.round() ?? _lastIndex;
        if (currentPage != widget.currentIndex) {
          _pageController.animateToPage(
            widget.currentIndex,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final artworkSize = size.width * 0.78;

    final songs =
        widget.queue.isNotEmpty ? widget.queue : [widget.currentSong];
    final activeIdx = widget.currentIndex.clamp(0, songs.length - 1);

    return SizedBox(
      height: artworkSize + 16,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification) {
            _isUserDragging = true;
          } else if (notification is ScrollEndNotification) {
            _isUserDragging = false;
            final settledPage = _pageController.page?.round() ?? widget.currentIndex;
            if (settledPage != widget.currentIndex &&
                settledPage >= 0 &&
                settledPage < songs.length) {
              _lastIndex = settledPage;
              HapticFeedback.lightImpact();
              ref.read(playerProvider.notifier).skipToIndex(settledPage);
            }
          }
          return false;
        },
        child: PageView.builder(
          controller: _pageController,
          clipBehavior: Clip.none,
          physics: const BouncingScrollPhysics(),
          itemCount: songs.length,
          itemBuilder: (context, index) {
            final song = songs[index];
            final isCenter = index == activeIdx;

            return AnimatedBuilder(
              animation: _pageController,
              builder: (context, child) {
                double scale = 1.0;
                double opacity = 1.0;
                if (_pageController.position.haveDimensions) {
                  final page = _pageController.page ?? _lastIndex.toDouble();
                  final diff = (page - index).abs();
                  scale = (1.0 - (diff * 0.12)).clamp(0.86, 1.0);
                  opacity = (1.0 - (diff * 0.25)).clamp(0.65, 1.0);
                } else {
                  scale = isCenter ? 1.0 : 0.88;
                  opacity = isCenter ? 1.0 : 0.75;
                }

                return Center(
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.scale(
                      scale: scale,
                      child: AnimatedScale(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        scale: isCenter && widget.isPlaying ? 1.0 : 0.94,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (isCenter) {
                              widget.onTapCenter?.call();
                            } else {
                              _pageController.animateToPage(
                                index,
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOutCubic,
                              );
                            }
                          },
                          child: Container(
                            width: artworkSize,
                            height: artworkSize,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: isCenter
                                      ? widget.glowColor.withAlpha(
                                          widget.isPlaying ? 65 : 25)
                                      : Colors.transparent,
                                  blurRadius:
                                      isCenter && widget.isPlaying ? 28 : 14,
                                  spreadRadius: 0,
                                ),
                                BoxShadow(
                                  color: Colors.black.withAlpha(110),
                                  blurRadius: 24,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: ArtworkWidget(
                                key: ValueKey(song.id),
                                id: song.albumId,
                                songId: song.id,
                                type: ArtworkType.ALBUM,
                                size: artworkSize,
                                borderRadius: 24,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// ─── Favorite button ──────────────────────────────────────────────────────────

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.isFavorite, required this.onTap});
  final bool isFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isFavorite
              ? AppColors.brandPink.withAlpha(30)
              : AppColors.darkCard,
          shape: BoxShape.circle,
          border: Border.all(
            color:
                isFavorite ? AppColors.brandPink : AppColors.darkBorder,
            width: 1,
          ),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Icon(
            isFavorite
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            key: ValueKey(isFavorite),
            color:
                isFavorite ? AppColors.brandPink : AppColors.textSecondaryDark,
            size: 20,
          ),
        ),
      ),
    );
  }
}

// ─── Progress section ─────────────────────────────────────────────────────────

class _ProgressSection extends ConsumerStatefulWidget {
  const _ProgressSection({required this.position, required this.duration});
  final Duration position;
  final Duration duration;

  @override
  ConsumerState<_ProgressSection> createState() => _ProgressSectionState();
}

class _ProgressSectionState extends ConsumerState<_ProgressSection> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final duration = widget.duration;
    final position = widget.position;
    final progress = duration.inMilliseconds > 0
        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final displayProgress = _dragValue ?? progress;
    final displayElapsed = _dragValue != null
        ? Duration(
            milliseconds:
                (_dragValue! * duration.inMilliseconds).round(),
          )
        : position;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        children: [
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: Theme.of(context).colorScheme.primary,
              inactiveTrackColor: AppColors.darkBorder,
              thumbColor: Colors.white,
              overlayColor: Theme.of(context).colorScheme.primary.withAlpha(40),
              thumbShape:
                  const RoundSliderThumbShape(enabledThumbRadius: 6),
              trackHeight: 3,
              overlayShape:
                  const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: displayProgress,
              onChangeStart: (val) {
                setState(() => _dragValue = val);
              },
              onChanged: (val) {
                setState(() => _dragValue = val);
              },
              onChangeEnd: (val) {
                final targetMs =
                    (val * duration.inMilliseconds).round();
                ref
                    .read(playerProvider.notifier)
                    .seekTo(Duration(milliseconds: targetMs));
                setState(() => _dragValue = null);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  displayElapsed.toShortReadable(),
                  style: const TextStyle(
                    color: AppColors.textTertiaryDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  duration.toShortReadable(),
                  style: const TextStyle(
                    color: AppColors.textTertiaryDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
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

// ─── Controls section ─────────────────────────────────────────────────────────

class _ControlsSection extends ConsumerWidget {
  const _ControlsSection({
    required this.isPlaying,
    required this.buffering,
    required this.repeatMode,
    required this.shuffleEnabled,
  });

  final bool isPlaying;
  final bool buffering;
  final ApexRepeatMode repeatMode;
  final bool shuffleEnabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.read(playerProvider.notifier);
    final accent = Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _IconBtn(
            icon: Icons.shuffle_rounded,
            size: 24,
            color: shuffleEnabled
                ? accent
                : AppColors.textTertiaryDark,
            onTap: () => player.toggleShuffle(),
            dotColor: shuffleEnabled ? accent : null,
          ),
          _IconBtn(
            icon: Icons.skip_previous_rounded,
            size: 36,
            color: AppColors.textPrimaryDark,
            onTap: () => player.previous(),
          ),
          _BigPlayBtn(
            isPlaying: isPlaying,
            buffering: buffering,
            onTap: () => player.togglePlayPause(),
          ),
          _IconBtn(
            icon: Icons.skip_next_rounded,
            size: 36,
            color: AppColors.textPrimaryDark,
            onTap: () => player.next(),
          ),
          _IconBtn(
            icon: repeatMode == ApexRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            size: 24,
            color: repeatMode != ApexRepeatMode.off
                ? accent
                : AppColors.textTertiaryDark,
            onTap: () => player.cycleRepeat(),
            dotColor:
                repeatMode != ApexRepeatMode.off ? accent : null,
          ),
        ],
      ),
    );
  }
}

class _BigPlayBtn extends StatelessWidget {
  const _BigPlayBtn({
    required this.isPlaying,
    required this.buffering,
    required this.onTap,
  });

  final bool isPlaying;
  final bool buffering;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accent, accent.withAlpha(200)],
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withAlpha(isPlaying ? 120 : 60),
              blurRadius: isPlaying ? 24 : 12,
              spreadRadius: isPlaying ? 2 : 0,
            ),
          ],
        ),
        child: buffering
            ? const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                ),
              )
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  key: ValueKey(isPlaying),
                  color: Colors.white,
                  size: 34,
                ),
              ),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({
    required this.icon,
    required this.size,
    required this.color,
    required this.onTap,
    this.dotColor,
  });

  final IconData icon;
  final double size;
  final Color color;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: size, color: color),
          if (dotColor != null) ...[
            const SizedBox(height: 3),
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Bottom action row ────────────────────────────────────────────────────────

class _BottomActions extends StatelessWidget {
  const _BottomActions({
    required this.song,
    this.isShowingLyrics = false,
    this.onToggleLyrics,
    this.isShowingVisualizer = false,
    this.onToggleVisualizer,
  });

  final ApexSong song;
  final bool isShowingLyrics;
  final VoidCallback? onToggleLyrics;
  final bool isShowingVisualizer;
  final VoidCallback? onToggleVisualizer;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _ActionItem(
            icon: isShowingLyrics ? Icons.lyrics_rounded : Icons.lyrics_outlined,
            label: 'Lyrics',
            iconColor: isShowingVisualizer
                ? AppColors.textTertiaryDark.withAlpha(80)
                : (isShowingLyrics ? accent : null),
            labelColor: isShowingVisualizer
                ? AppColors.textTertiaryDark.withAlpha(80)
                : (isShowingLyrics ? accent : null),
            onTap: isShowingVisualizer ? null : onToggleLyrics,
          ),
          _ActionItem(
            icon: Icons.queue_music_rounded,
            label: 'Queue',
            onTap: () => context.push('/queue'),
          ),
          _ActionItem(
            icon: Icons.graphic_eq_rounded,
            label: 'Visualizer',
            iconColor: isShowingVisualizer ? accent : null,
            labelColor: isShowingVisualizer ? accent : null,
            onTap: onToggleVisualizer ?? () {},
          ),
          _ActionItem(
            icon: Icons.equalizer_rounded,
            label: 'Equalizer',
            onTap: () => context.push('/equalizer'),
          ),
        ],
      ),
    );
  }
}

class _ActionItem extends StatelessWidget {
  const _ActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
    this.labelColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 22,
            color: iconColor ?? AppColors.textSecondaryDark,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: labelColor ?? AppColors.textTertiaryDark,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Smooth auto-scrolling marquee text for long song titles.
/// Fits without scrolling when within bounds, and glides back and forth when overflowing.
class MarqueeTitleText extends StatefulWidget {
  const MarqueeTitleText({
    super.key,
    required this.text,
    required this.style,
  });

  final String text;
  final TextStyle style;

  @override
  State<MarqueeTitleText> createState() => _MarqueeTitleTextState();
}

class _MarqueeTitleTextState extends State<MarqueeTitleText> {
  late final ScrollController _scrollController;
  bool _isScrolling = false;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startScrollingIfNeeded());
  }

  @override
  void didUpdateWidget(covariant MarqueeTitleText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _isScrolling = false;
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _startScrollingIfNeeded());
    }
  }

  @override
  void dispose() {
    _isScrolling = false;
    _scrollController.dispose();
    super.dispose();
  }

  void _startScrollingIfNeeded() {
    if (!mounted || !_scrollController.hasClients) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent <= 2) return;

    _isScrolling = true;
    _scrollCycle();
  }

  void _scrollCycle() async {
    if (!mounted || !_isScrolling || !_scrollController.hasClients) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent <= 2) return;

    // Pause at beginning (1.8 seconds)
    await Future.delayed(const Duration(milliseconds: 1800));
    if (!mounted || !_isScrolling || !_scrollController.hasClients) return;

    // Smooth forward scroll
    final durationMs = (maxExtent * 36).clamp(1500, 12000).toInt();
    await _scrollController.animateTo(
      maxExtent,
      duration: Duration(milliseconds: durationMs),
      curve: Curves.easeInOut,
    );

    // Pause at end (1.6 seconds)
    await Future.delayed(const Duration(milliseconds: 1600));
    if (!mounted || !_isScrolling || !_scrollController.hasClients) return;

    // Smooth return scroll to beginning
    await _scrollController.animateTo(
      0,
      duration: Duration(milliseconds: durationMs),
      curve: Curves.easeInOut,
    );

    // Continue cycle
    if (mounted && _isScrolling) {
      _scrollCycle();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textPainter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 1,
          textDirection: TextDirection.ltr,
        )..layout();

        final overflow = textPainter.width > constraints.maxWidth;

        if (!overflow) {
          return Text(
            widget.text,
            style: widget.style,
            maxLines: 1,
          );
        }

        return SizedBox(
          width: constraints.maxWidth,
          child: SingleChildScrollView(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Text(
              widget.text,
              style: widget.style,
              maxLines: 1,
              softWrap: false,
            ),
          ),
        );
      },
    );
  }
}
