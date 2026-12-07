import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/database/models/playlist_db_model.dart';
import '../../shared/providers/infrastructure_providers.dart';
import '../player/player_provider.dart';
import '../library/library_provider.dart';

class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistsAsync = ref.watch(allPlaylistsProvider);
    final favoritesAsync = ref.watch(favoritesProvider);

    final isLight = Theme.of(context).brightness == Brightness.light;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        title: Text(
          'Playlists',
          style: TextStyle(
            color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: AppColors.brandPurple),
            onPressed: () => _showCreatePlaylist(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          // Favorites special tile
          _SpecialPlaylistTile(
            icon: Icons.favorite_rounded,
            iconColor: AppColors.brandPink,
            title: 'Favorites',
            subtitle: '${favoritesAsync.when(data: (s) => s.length, loading: () => 0, error: (_, _) => 0)} songs',
            onTap: () => context.push('/playlists/favorites'),
          ),
          const Divider(color: AppColors.darkBorder, height: 1),

          // User playlists
          Expanded(
            child: playlistsAsync.when(
              data: (playlists) {
                if (playlists.isEmpty) {
                  return const _EmptyPlaylists();
                }
                return ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 100),
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    return _PlaylistTile(
                      playlist: playlist,
                      onTap: () =>
                          context.push('/playlists/${playlist.id}'),
                      onDelete: () => _confirmDelete(context, ref, playlist),
                    );
                  },
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.brandPurple),
              ),
              error: (_, _) => const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }

  void _showCreatePlaylist(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('New Playlist',
            style: TextStyle(color: AppColors.textPrimaryDark)),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          style: const TextStyle(color: AppColors.textPrimaryDark),
          cursorColor: AppColors.brandPurple,
          decoration: const InputDecoration(
            hintText: 'Playlist name',
            hintStyle: TextStyle(color: AppColors.textTertiaryDark),
          ),
          onSubmitted: (_) async {
            if (nameCtrl.text.isNotEmpty) {
              await ref
                  .read(playlistDaoProvider)
                  .createPlaylist(nameCtrl.text);
              ref.invalidate(allPlaylistsProvider);
              if (ctx.mounted) Navigator.pop(ctx);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          ),
          TextButton(
            onPressed: () async {
              if (nameCtrl.text.isNotEmpty) {
                await ref
                    .read(playlistDaoProvider)
                    .createPlaylist(nameCtrl.text);
                ref.invalidate(allPlaylistsProvider);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('Create',
                style: TextStyle(color: AppColors.brandPurple)),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(
      BuildContext context, WidgetRef ref, PlaylistDbModel playlist) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Playlist',
            style: TextStyle(color: AppColors.textPrimaryDark)),
        content: Text('Delete "${playlist.name}"?',
            style: const TextStyle(color: AppColors.textSecondaryDark)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textSecondaryDark)),
          ),
          TextButton(
            onPressed: () async {
              await ref.read(playlistDaoProvider).deletePlaylist(playlist.id);
              ref.invalidate(allPlaylistsProvider);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Delete',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
  }
}

class _SpecialPlaylistTile extends StatelessWidget {
  const _SpecialPlaylistTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [iconColor.withAlpha(40), iconColor.withAlpha(10)],
          ),
          borderRadius: BorderRadius.circular(10),
          border:
              Border.all(color: iconColor.withAlpha(80), width: 0.5),
        ),
        child: Icon(icon, color: iconColor, size: 24),
      ),
      title: Text(title,
          style: const TextStyle(
              color: AppColors.textPrimaryDark, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle,
          style: const TextStyle(color: AppColors.textSecondaryDark)),
      trailing: const Icon(Icons.chevron_right_rounded,
          color: AppColors.textTertiaryDark),
      onTap: onTap,
    );
  }
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({
    required this.playlist,
    required this.onTap,
    required this.onDelete,
  });

  final PlaylistDbModel playlist;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.darkCard,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.queue_music_rounded,
            color: AppColors.brandPurple, size: 24),
      ),
      title: Text(playlist.name,
          style: const TextStyle(
              color: AppColors.textPrimaryDark, fontWeight: FontWeight.w500)),
      subtitle: Text(
        '${playlist.songCount} songs · ${_formatDate(playlist.updatedAt)}',
        style: const TextStyle(color: AppColors.textSecondaryDark),
      ),
      trailing: PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert_rounded,
            color: AppColors.textTertiaryDark),
        color: const Color(0xFF1A1A2E),
        onSelected: (val) {
          if (val == 'delete') onDelete();
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'delete',
            child: Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  String _formatDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inDays < 1) return 'Today';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}

class _EmptyPlaylists extends StatelessWidget {
  const _EmptyPlaylists();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.queue_music_rounded,
              size: 72, color: AppColors.darkBorder),
          SizedBox(height: AppSpacing.base),
          Text('No playlists yet',
              style: TextStyle(
                  color: AppColors.textSecondaryDark, fontSize: 16)),
          SizedBox(height: AppSpacing.sm),
          Text('Tap + to create your first playlist',
              style: TextStyle(
                  color: AppColors.textTertiaryDark, fontSize: 13)),
        ],
      ),
    );
  }
}
