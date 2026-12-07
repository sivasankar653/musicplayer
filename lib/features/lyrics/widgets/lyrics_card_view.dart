import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/song_model.dart';
import '../../player/player_provider.dart';
import '../models/lyrics_model.dart';
import '../providers/lyrics_state_provider.dart';
import 'manual_lyrics_dialog.dart';
import 'manual_lyrics_editor_sheet.dart';

/// Interactive Lyrics Card with:
/// - Real-time line-by-line synchronized highlight
/// - Word-by-word karaoke synchronization
/// - Interactive tap-to-seek
/// - Non-fighting smooth auto-scrolling
/// - Plain lyrics fallback
/// - Manual search & flip-back controls
class LyricsCardView extends ConsumerStatefulWidget {
  const LyricsCardView({
    super.key,
    required this.song,
    required this.height,
    required this.onTapFlipBack,
  });

  final ApexSong song;
  final double height;
  final VoidCallback onTapFlipBack;

  @override
  ConsumerState<LyricsCardView> createState() => _LyricsCardViewState();
}

class _LyricsCardViewState extends ConsumerState<LyricsCardView> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  int _lastActiveIndex = -1;
  bool _isUserScrolled = false;
  int? _seekTargetIndex;
  Timer? _seekLockTimer;

  @override
  void dispose() {
    _seekLockTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LyricsCardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) {
      _seekLockTimer?.cancel();
      _seekTargetIndex = null;
      _isUserScrolled = false;
      _lastActiveIndex = -1;
      _lineKeys.clear();
    }
  }

  void _scrollToActiveIndex(int index, {bool animate = true}) {
    if (index < 0 || !_scrollController.hasClients) return;

    final key = _lineKeys[index];
    final currentContext = key?.currentContext;
    if (currentContext != null) {
      Scrollable.ensureVisible(
        currentContext,
        alignment: 0.5,
        duration: Duration(milliseconds: animate ? 320 : 0),
        curve: Curves.easeOutCubic,
      );
    } else {
      // Calculate estimated offset based on line height
      const approxLineHeight = 48.0;
      final targetOffset = (index * approxLineHeight).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      if (animate) {
        _scrollController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        ).then((_) {
          if (!mounted) return;
          final postContext = _lineKeys[index]?.currentContext;
          if (postContext != null && postContext.mounted) {
            Scrollable.ensureVisible(
              postContext,
              alignment: 0.5,
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
            );
          }
        });
      } else {
        _scrollController.jumpTo(targetOffset);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lyricsState = ref.watch(lyricsProvider);
    final positionAsync = ref.watch(positionProvider);
    final currentPosition = positionAsync.value ?? Duration.zero;

    final lyrics = lyricsState.lyrics;
    final isSynchronized = lyricsState.isSynchronized && lyrics != null;

    // Apply song-specific timing offset
    final effectivePosition = currentPosition + lyricsState.timeOffset;

    final computedIndex = (isSynchronized && lyrics.lines.isNotEmpty)
        ? lyrics.getActiveLineIndex(effectivePosition)
        : -1;

    // Release seek lock as soon as the audio position reaches the targeted line
    if (_seekTargetIndex != null && computedIndex == _seekTargetIndex) {
      _seekTargetIndex = null;
      _seekLockTimer?.cancel();
    }

    // Honor explicit tap-to-seek target during asynchronous audio seeking
    final activeIndex = _seekTargetIndex ?? computedIndex;

    // Trigger auto-scroll to center when active line index changes and user is not manually browsing
    if (activeIndex != _lastActiveIndex && activeIndex >= 0) {
      _lastActiveIndex = activeIndex;
      if (!_isUserScrolled) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && lyrics != null) {
            _scrollToActiveIndex(activeIndex);
          }
        });
      }
    }

    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          // Main lyrics content directly displayed on the page background
          Positioned.fill(
            child: NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (notification.depth == 0 &&
                    notification.direction != ScrollDirection.idle) {
                  if (!_isUserScrolled) {
                    setState(() => _isUserScrolled = true);
                  }
                }
                return false;
              },
              child: _buildBody(
                context,
                lyricsState,
                lyrics,
                activeIndex,
                effectivePosition,
              ),
            ),
          ),

          // Options button at top right (search, manual edit, delete)
          Positioned(
            top: 0,
            right: 0,
            child: Material(
              color: Colors.transparent,
              child: PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: AppColors.textTertiaryDark,
                ),
                color: const Color(0xFF1E1C2E),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                onSelected: (val) async {
                  if (val == 'search') {
                    ManualLyricsDialog.show(context, widget.song);
                  } else if (val == 'manual') {
                    ManualLyricsEditorSheet.show(context, widget.song);
                  } else if (val == 'delete') {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        backgroundColor: const Color(0xFF1B1B26),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18)),
                        title: const Text('Delete Lyrics?',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                        content: Text(
                          'Are you sure you want to delete lyrics for "${widget.song.displayTitle}"?',
                          style: const TextStyle(
                              color: AppColors.textSecondaryDark,
                              fontSize: 13.5),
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
                              backgroundColor: Colors.redAccent,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await ref
                          .read(lyricsProvider.notifier)
                          .deleteLyrics(widget.song);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                'Lyrics cleared for "${widget.song.displayTitle}"'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    }
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'search',
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded,
                            size: 18, color: AppColors.brandPurple),
                        SizedBox(width: 10),
                        Text('Search Online',
                            style: TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'manual',
                    child: Row(
                      children: [
                        Icon(Icons.edit_note_rounded,
                            size: 18, color: AppColors.brandCyan),
                        SizedBox(width: 10),
                        Text('Add / Edit Manually',
                            style: TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  if (lyricsState.hasLyrics)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded,
                              size: 18, color: Colors.redAccent),
                          SizedBox(width: 10),
                          Text('Delete Lyrics',
                              style: TextStyle(color: Colors.redAccent)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Floating "Sync with song" option when user scrolled away
          if (_isUserScrolled && isSynchronized && activeIndex >= 0)
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _isUserScrolled = false;
                        _seekTargetIndex = null;
                      });
                      _scrollToActiveIndex(activeIndex);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppColors.brandPurple.withAlpha(240),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withAlpha(80),
                          width: 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(160),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sync_rounded,
                              size: 14, color: Colors.white),
                          SizedBox(width: 6),
                          Text(
                            'Sync with song',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    LyricsState state,
    SongLyrics? lyrics,
    int activeIndex,
    Duration currentPosition,
  ) {
    if (state.status == LyricsStatus.loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                color: AppColors.brandPurple,
                strokeWidth: 2.5,
              ),
            ),
            SizedBox(height: 12),
            Text(
              'Finding lyrics online...',
              style: TextStyle(
                color: AppColors.textSecondaryDark,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    if (state.status == LyricsStatus.notFound || lyrics == null || !lyrics.hasLyrics) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.darkCard,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.darkBorder),
                ),
                child: const Icon(
                  Icons.lyrics_outlined,
                  color: AppColors.textTertiaryDark,
                  size: 28,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'No Lyrics Found',
                style: TextStyle(
                  color: AppColors.textPrimaryDark,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Telugu film songs can be searched with alternate movie or title spellings.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondaryDark,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: () =>
                        ManualLyricsDialog.show(context, widget.song),
                    icon: const Icon(Icons.search_rounded, size: 16),
                    label: const Text('Search Online',
                        style: TextStyle(fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandPurple,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () =>
                        ManualLyricsEditorSheet.show(context, widget.song),
                    icon: const Icon(Icons.edit_note_rounded, size: 16),
                    label: const Text('Add Manually',
                        style: TextStyle(fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.brandCyan,
                      side: const BorderSide(color: AppColors.brandCyan),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // Unsynchronized plain lyrics view
    if (lyrics.syncType == LyricsSyncType.none) {
      return ListView.builder(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        itemCount: lyrics.lines.length,
        itemBuilder: (context, index) {
          final line = lyrics.lines[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              line.text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimaryDark,
                fontSize: lyrics.isTelugu ? 16 : 15,
                height: lyrics.isTelugu ? 1.7 : 1.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          );
        },
      );
    }

    // Synchronized lines (line-by-line & word-by-word karaoke)
    final verticalPad = (widget.height - 48.0) / 2;
    return ListView.builder(
      controller: _scrollController,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: verticalPad),
      itemCount: lyrics.lines.length,
      itemBuilder: (context, index) {
        final line = lyrics.lines[index];
        final isActive = index == activeIndex;
        final isPassed = index < activeIndex;

        return _SynchronizedLineTile(
          key: _lineKeys.putIfAbsent(index, () => GlobalKey()),
          line: line,
          lineIndex: index,
          isActive: isActive,
          isPassed: isPassed,
          isTelugu: lyrics.isTelugu,
          isWordKaraoke: state.isWordKaraokeMode && line.hasWordTimings,
          currentPosition: currentPosition,
          onTapSeek: () {
            HapticFeedback.selectionClick();
            _seekLockTimer?.cancel();
            setState(() {
              _seekTargetIndex = index;
              _isUserScrolled = false;
              _lastActiveIndex = index;
            });
            _seekLockTimer = Timer(const Duration(milliseconds: 1200), () {
              if (mounted) {
                setState(() => _seekTargetIndex = null);
              }
            });

            final targetPosition = line.timestamp - state.timeOffset;
            ref.read(playerProvider.notifier).seekTo(
              targetPosition < Duration.zero ? Duration.zero : targetPosition,
            );
            _scrollToActiveIndex(index);
          },
        );
      },
    );
  }
}

class _SynchronizedLineTile extends StatelessWidget {
  const _SynchronizedLineTile({
    super.key,
    required this.line,
    required this.lineIndex,
    required this.isActive,
    required this.isPassed,
    required this.isTelugu,
    required this.isWordKaraoke,
    required this.currentPosition,
    required this.onTapSeek,
  });

  final LyricLine line;
  final int lineIndex;
  final bool isActive;
  final bool isPassed;
  final bool isTelugu;
  final bool isWordKaraoke;
  final Duration currentPosition;
  final VoidCallback onTapSeek;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTapSeek,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          style: TextStyle(
            color: isActive
                ? Colors.white
                : isPassed
                    ? AppColors.textTertiaryDark.withAlpha(160)
                    : AppColors.textSecondaryDark.withAlpha(120),
            fontSize: isActive ? (isTelugu ? 18.5 : 17.5) : (isTelugu ? 16.0 : 15.0),
            fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
            height: isTelugu ? 1.7 : 1.45,
            shadows: isActive
                ? [
                    BoxShadow(
                      color: AppColors.brandPurple.withAlpha(120),
                      blurRadius: 16,
                    ),
                  ]
                : null,
          ),
          child: isWordKaraoke && isActive
              ? _KaraokeLineWidget(
                  line: line,
                  currentPosition: currentPosition,
                  isTelugu: isTelugu,
                )
              : Text(
                  line.text,
                  textAlign: TextAlign.center,
                ),
        ),
      ),
    );
  }
}

/// Renders genuine word-by-word karaoke text with progressive highlight
class _KaraokeLineWidget extends StatelessWidget {
  const _KaraokeLineWidget({
    required this.line,
    required this.currentPosition,
    required this.isTelugu,
  });

  final LyricLine line;
  final Duration currentPosition;
  final bool isTelugu;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 5,
      runSpacing: 4,
      children: line.words.map((word) {
        final hasSung = currentPosition >= word.endTime;
        final isSinging =
            currentPosition >= word.startTime && currentPosition < word.endTime;

        Color wordColor;
        FontWeight weight = FontWeight.bold;
        List<Shadow>? shadows;

        if (isSinging) {
          wordColor = AppColors.brandPink;
          shadows = [
            const Shadow(
              color: AppColors.brandPink,
              blurRadius: 14,
            ),
          ];
        } else if (hasSung) {
          wordColor = Colors.white;
          shadows = [
            Shadow(
              color: AppColors.brandPurple.withAlpha(140),
              blurRadius: 10,
            ),
          ];
        } else {
          wordColor = Colors.white.withAlpha(110);
        }

        return Text(
          word.word,
          style: TextStyle(
            color: wordColor,
            fontWeight: weight,
            fontSize: isTelugu ? 18.5 : 17.5,
            shadows: shadows,
          ),
        );
      }).toList(),
    );
  }
}
