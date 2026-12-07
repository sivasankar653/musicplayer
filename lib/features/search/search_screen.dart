import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/song_model.dart';
import '../../shared/widgets/song_tile.dart';
import '../player/player_provider.dart';
import '../library/library_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _focus.requestFocus(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(searchQueryProvider);
    final resultsAsync = ref.watch(searchResultsProvider);
    final currentSong = ref.watch(currentSongProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          focusNode: _focus,
          style: const TextStyle(color: AppColors.textPrimaryDark, fontSize: 16),
          cursorColor: AppColors.brandPurple,
          decoration: InputDecoration(
            hintText: 'Search songs, artists, albums...',
            hintStyle: const TextStyle(
              color: AppColors.textTertiaryDark,
              fontSize: 16,
            ),
            border: InputBorder.none,
            prefixIcon: const Icon(Icons.search_rounded,
                color: AppColors.textSecondaryDark),
            suffixIcon: query.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: AppColors.textSecondaryDark),
                    onPressed: () {
                      _controller.clear();
                      ref.read(searchQueryProvider.notifier).state = '';
                    },
                  )
                : null,
          ),
          onChanged: (value) {
            ref.read(searchQueryProvider.notifier).state = value;
          },
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded,
              color: AppColors.textPrimaryDark),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/home');
            }
          },
        ),
      ),
      body: query.isEmpty
          ? const _SearchEmptyState()
          : resultsAsync.when(
              data: (results) => results.isEmpty
                  ? const _NoResultsState()
                  : _ResultsList(
                      results: results,
                      currentSong: currentSong,
                    ),
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.brandPurple),
              ),
              error: (e, _) => Center(
                child: Text('Error: $e',
                    style: const TextStyle(color: AppColors.error)),
              ),
            ),
    );
  }
}

class _ResultsList extends ConsumerWidget {
  const _ResultsList({required this.results, required this.currentSong});
  final List<ApexSong> results;
  final ApexSong? currentSong;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 120),
      itemCount: results.length,
      itemBuilder: (context, index) {
        final song = results[index];
        return SongTile(
          song: song,
          isPlaying: currentSong?.id == song.id,
          onTap: () =>
              ref.read(playerProvider.notifier).playSongs(results, startIndex: index),
        );
      },
    );
  }
}

class _SearchEmptyState extends StatelessWidget {
  const _SearchEmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_rounded, size: 72, color: AppColors.darkBorder),
          SizedBox(height: AppSpacing.base),
          Text(
            'Search your library',
            style: TextStyle(
              color: AppColors.textSecondaryDark,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: AppSpacing.sm),
          Text(
            'Find songs, artists, and albums',
            style: TextStyle(
              color: AppColors.textTertiaryDark,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoResultsState extends StatelessWidget {
  const _NoResultsState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.music_off_rounded, size: 64, color: AppColors.darkBorder),
          SizedBox(height: AppSpacing.base),
          Text(
            'No results found',
            style: TextStyle(
              color: AppColors.textSecondaryDark,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
