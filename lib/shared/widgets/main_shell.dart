import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/player/mini_player.dart';
import '../../core/theme/app_colors.dart';
import '../../features/player/now_playing_screen.dart';
import '../../features/player/player_provider.dart';
import '../../features/player/player_expanded_provider.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _expand() {
    _animController.animateTo(1.0, curve: Curves.easeOutCubic);
    if (!ref.read(playerExpandedProvider)) {
      ref.read(playerExpandedProvider.notifier).expand();
    }
  }

  void _collapse() {
    _animController.animateTo(0.0, curve: Curves.easeOutCubic);
    if (ref.read(playerExpandedProvider)) {
      ref.read(playerExpandedProvider.notifier).collapse();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(playerExpandedProvider, (_, expanded) {
      if (expanded && _animController.value < 1.0) {
        _animController.animateTo(1.0, curve: Curves.easeOutCubic);
      } else if (!expanded && _animController.value > 0.0) {
        _animController.animateTo(0.0, curve: Curves.easeOutCubic);
      }
    });

    final currentSong = ref.watch(currentSongProvider);
    final location = GoRouterState.of(context).uri.toString();
    final currentIndex = _locationToIndex(location);
    final size = MediaQuery.of(context).size;
    final bottomNavHeight = 60.0 + MediaQuery.of(context).padding.bottom;
    const miniPlayerHeight = 72.0;

    final isExpanded = ref.watch(playerExpandedProvider);
    final isPlayerOpen = isExpanded || _animController.value > 0.05;

    return PopScope(
      canPop: !isPlayerOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isPlayerOpen) {
          _collapse();
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Stack(
          children: [
            // 1. Primary Page Content
            Positioned.fill(
              bottom: currentSong != null
                  ? bottomNavHeight + miniPlayerHeight
                  : bottomNavHeight,
              child: widget.child,
            ),

            // 2. Bottom Navigation Bar (slides down as player expands)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedBuilder(
                animation: _animController,
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(0, _animController.value * bottomNavHeight),
                    child: child,
                  );
                },
                child: _BottomNav(currentIndex: currentIndex),
              ),
            ),

            // 3. Mini Player (docked above bottom nav bar when collapsed, slides down with nav bar on expand)
            if (currentSong != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedBuilder(
                  animation: _animController,
                  builder: (context, child) {
                    final progress = _animController.value;
                    if (progress >= 0.95) return const SizedBox.shrink();

                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: bottomNavHeight * (1.0 - progress),
                      ),
                      child: Opacity(
                        opacity: (1.0 - (progress * 2.5)).clamp(0.0, 1.0),
                        child: IgnorePointer(
                          ignoring: progress >= 0.85,
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: MiniPlayer(
                    onExpand: _expand,
                    onVerticalDragUpdate: (details) {
                      final delta = details.primaryDelta ?? 0;
                      if (delta != 0) {
                        _animController.value =
                            (_animController.value - (delta / size.height))
                                .clamp(0.0, 1.0);
                      }
                    },
                    onVerticalDragEnd: (details) {
                      final velocity = details.primaryVelocity ?? 0;
                      if (velocity < -200 || _animController.value > 0.25) {
                        _expand();
                      } else {
                        _collapse();
                      }
                    },
                    embedded: false,
                  ),
                ),
              ),

            // 4. Full Now Playing Screen Bottom Sheet (slides smoothly from bottom, 0 layout rebuilds)
            if (currentSong != null)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _animController,
                  builder: (context, child) {
                    final progress = _animController.value;
                    if (progress <= 0.001) return const SizedBox.shrink();

                    // Smooth bottom-sheet vertical slide
                    final translateY = (1.0 - progress) * size.height;

                    return Transform.translate(
                      offset: Offset(0, translateY),
                      child: child,
                    );
                  },
                  child: NowPlayingScreen(
                    onCollapse: _collapse,
                    onVerticalDragUpdate: (details) {
                      final delta = details.primaryDelta ?? 0;
                      if (delta != 0) {
                        _animController.value =
                            (_animController.value - (delta / size.height))
                                .clamp(0.0, 1.0);
                      }
                    },
                    onVerticalDragEnd: (details) {
                      final velocity = details.primaryVelocity ?? 0;
                      if (velocity > 250 || _animController.value < 0.70) {
                        _collapse();
                      } else {
                        _expand();
                      }
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  int _locationToIndex(String location) {
    if (location.startsWith('/library')) return 1;
    if (location.startsWith('/search')) return 2;
    if (location.startsWith('/playlists')) return 3;
    return 0; // home
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.currentIndex});
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      decoration: BoxDecoration(
        color: isLight
            ? const Color(0xFFFFFFFF).withAlpha(245)
            : const Color(0xFF0F0A1A).withAlpha(240),
        border: Border(
          top: BorderSide(
            color: isLight ? AppColors.lightBorder : AppColors.darkBorder.withAlpha(50),
            width: 0.5,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavItem(
                icon: Icons.home_rounded,
                label: 'Home',
                isSelected: currentIndex == 0,
                onTap: () => context.go('/home'),
              ),
              _NavItem(
                icon: Icons.library_music_rounded,
                label: 'Library',
                isSelected: currentIndex == 1,
                onTap: () => context.go('/library'),
              ),
              _NavItem(
                icon: Icons.search_rounded,
                label: 'Search',
                isSelected: currentIndex == 2,
                onTap: () => context.go('/search'),
              ),
              _NavItem(
                icon: Icons.playlist_play_rounded,
                label: 'Playlists',
                isSelected: currentIndex == 3,
                onTap: () => context.go('/playlists'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final unselectedColor = Theme.of(context).brightness == Brightness.light
        ? AppColors.textTertiaryLight
        : AppColors.textTertiaryDark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 24,
              color: isSelected ? primary : unselectedColor,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected ? primary : unselectedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
