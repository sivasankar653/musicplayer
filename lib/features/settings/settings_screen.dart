import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/constants/app_constants.dart';
import '../../shared/providers/infrastructure_providers.dart';
import '../../shared/providers/theme_provider.dart';
import '../../shared/widgets/apex_switch.dart';
import '../library/library_provider.dart';
import '../library/services/audio_tag_writer_service.dart';
import 'widgets/excluded_folders_sheet.dart';
import 'widgets/metadata_integration_sheet.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeProvider);

    final isLight = Theme.of(context).brightness == Brightness.light;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_rounded,
              color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/home');
            }
          },
        ),
        title: const Text(
          'Settings',
          style: TextStyle(color: AppColors.textPrimaryDark),
        ),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        children: [
          // ── Appearance ───────────────────────────────────────────────────
          _SettingSection(
            icon: Icons.palette_rounded,
            iconColor: AppColors.brandPurple,
            title: 'Appearance',
            subtitle: 'Theme, accent color, animations',
            onTap: () => _showAppearanceSheet(context, ref, themeState),
          ),

          // ── Audio ────────────────────────────────────────────────────────
          _SettingSection(
            icon: Icons.graphic_eq_rounded,
            iconColor: AppColors.brandCyan,
            title: 'Audio',
            subtitle: 'Equalizer, effects, playback',
            onTap: () => context.push('/equalizer'),
          ),

          // ── Library ──────────────────────────────────────────────────────
          _SettingSection(
            icon: Icons.library_music_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: 'Library',
            subtitle: 'Scan, stats, media folders',
            onTap: () => _showLibrarySheet(context, ref),
          ),
          _SettingSection(
            icon: Icons.folder_off_rounded,
            iconColor: const Color(0xFFEC4899),
            title: 'Excluded Folders',
            subtitle: 'Hide folders (e.g. WhatsApp, recordings) from scanning',
            onTap: () => ExcludedFoldersSheet.show(context),
          ),

          // ── Playback ─────────────────────────────────────────────────────
          _SettingSection(
            icon: Icons.play_circle_rounded,
            iconColor: const Color(0xFF22C55E),
            title: 'Playback',
            subtitle: 'Gapless, crossfade, sleep timer',
            onTap: () => _showPlaybackSheet(context, ref),
          ),

          // ── Visualizer ───────────────────────────────────────────────────
          _SettingSection(
            icon: Icons.waves_rounded,
            iconColor: AppColors.brandPurpleLight,
            title: 'Visualizer',
            subtitle: 'Style, quality, motion',
            onTap: () => context.push('/visualizer'),
          ),

          // ── Metadata & File Integration ─────────────────────────────────
          _SettingSection(
            icon: Icons.edit_note_rounded,
            iconColor: Theme.of(context).colorScheme.primary,
            title: 'Direct Edit Music Files',
            subtitle: ref.watch(directMetadataWriteProvider)
                ? 'Enabled — tag & cover edits write directly to audio files'
                : 'Ask before writing tag & cover edits to audio files',
            trailing: ApexSwitch(
              value: ref.watch(directMetadataWriteProvider),
              onChanged: (v) {
                ref.read(directMetadataWriteProvider.notifier).state = v;
                ref
                    .read(sharedPreferencesProvider)
                    .setBool('direct_metadata_write', v);
              },
            ),
            onTap: () {
              final next = !ref.read(directMetadataWriteProvider);
              ref.read(directMetadataWriteProvider.notifier).state = next;
              ref
                  .read(sharedPreferencesProvider)
                  .setBool('direct_metadata_write', next);
            },
          ),

          _SettingSection(
            icon: Icons.file_upload_outlined,
            iconColor: AppColors.brandCyan,
            title: 'Integrate Edits Into Music Files',
            subtitle: 'Embed saved album art, tags, and lyrics into songs',
            onTap: () => MetadataIntegrationSheet.show(context),
          ),

          // ── Data & Privacy ───────────────────────────────────────────────
          _SettingSection(
            icon: Icons.security_rounded,
            iconColor: const Color(0xFFEF4444),
            title: 'Data & Privacy',
            subtitle: 'Local data, clear history',
            onTap: () => _showPrivacySheet(context, ref),
          ),

          // ── About ────────────────────────────────────────────────────────
          _SettingSection(
            icon: Icons.info_rounded,
            iconColor: AppColors.textSecondaryDark,
            title: 'About',
            subtitle: 'Version ${AppConstants.appVersion}, licenses, open source',
            onTap: () => _showAboutDialog(context),
          ),
        ],
      ),
    );
  }

  void _showAppearanceSheet(BuildContext context, WidgetRef ref, ThemeState initialTheme) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141420),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final themeState = ref.watch(themeProvider);
          final primary = themeState.accentColor;

          return Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Appearance',
                    style: TextStyle(
                        color: AppColors.textPrimaryDark,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpacing.xl),
                const Text('Theme',
                    style: TextStyle(color: AppColors.textSecondaryDark, fontSize: 13)),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    _ThemeOption(
                      label: 'Dark',
                      icon: Icons.dark_mode_rounded,
                      accentColor: primary,
                      selected: themeState.mode == AppThemeMode.dark,
                      onTap: () => ref.read(themeProvider.notifier).setThemeMode(AppThemeMode.dark),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    _ThemeOption(
                      label: 'Light',
                      icon: Icons.light_mode_rounded,
                      accentColor: primary,
                      selected: themeState.mode == AppThemeMode.light,
                      onTap: () => ref.read(themeProvider.notifier).setThemeMode(AppThemeMode.light),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    _ThemeOption(
                      label: 'System',
                      icon: Icons.phone_android_rounded,
                      accentColor: primary,
                      selected: themeState.mode == AppThemeMode.system,
                      onTap: () => ref.read(themeProvider.notifier).setThemeMode(AppThemeMode.system),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                const Text('Accent Color',
                    style: TextStyle(color: AppColors.textSecondaryDark, fontSize: 13)),
                const SizedBox(height: AppSpacing.md),
                _AccentColorPicker(ref: ref, current: themeState.accentColor),
                const SizedBox(height: AppSpacing.xl),
                _ToggleRow(
                  label: 'Enable Animations',
                  value: themeState.animationsEnabled,
                  onChanged: (v) => ref.read(themeProvider.notifier).setAnimationsEnabled(v),
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showPlaybackSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141420),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Playback',
                style: TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w700)),
            SizedBox(height: AppSpacing.xl),
            _ToggleRowSimple(label: 'Gapless Playback', value: true),
            SizedBox(height: AppSpacing.md),
            _ToggleRowSimple(label: 'Auto-play on Bluetooth', value: false),
            SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  void _showPrivacySheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141420),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Data & Privacy',
                style: TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: AppSpacing.base),
            const Text(
              'APEX stores all data locally on your device. No data is sent to external servers. Music metadata, playlists, and listening history are private.',
              style: TextStyle(
                  color: AppColors.textSecondaryDark, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: AppSpacing.xl),
            TextButton.icon(
              onPressed: () {
                // Clear history
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
              label: const Text('Clear Listening History',
                  style: TextStyle(color: AppColors.error)),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  void _showLibrarySheet(BuildContext context, WidgetRef ref) {
    final songsCount = ref.watch(allSongsProvider).value?.length ?? 0;
    final albumsCount = ref.watch(allAlbumsProvider).value?.length ?? 0;
    final artistsCount = ref.watch(allArtistsProvider).value?.length ?? 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141422),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withAlpha(30),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.library_music_rounded,
                      color: Color(0xFFF59E0B), size: 24),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Music Library',
                        style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Local audio storage & indexing',
                        style: TextStyle(
                          color: AppColors.textSecondaryDark,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            // Statistics Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.darkCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.darkBorder),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _LibraryStat(label: 'Tracks', count: songsCount),
                  Container(width: 1, height: 28, color: AppColors.darkBorder),
                  _LibraryStat(label: 'Albums', count: albumsCount),
                  Container(width: 1, height: 28, color: AppColors.darkBorder),
                  _LibraryStat(label: 'Artists', count: artistsCount),
                ],
              ),
            ),
            // Manage Excluded Folders Tile
            Container(
              decoration: BoxDecoration(
                color: AppColors.darkCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.darkBorder),
              ),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.brandPurple.withAlpha(25),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.folder_off_rounded,
                    color: AppColors.brandPurple,
                    size: 22,
                  ),
                ),
                title: const Text(
                  'Manage Excluded Folders',
                  style: TextStyle(
                    color: AppColors.textPrimaryDark,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: const Text(
                  'Hide folders (e.g. WhatsApp, recordings) from scanning',
                  style: TextStyle(
                    color: AppColors.textSecondaryDark,
                    fontSize: 12,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppColors.textTertiaryDark),
                onTap: () {
                  Navigator.pop(ctx);
                  ExcludedFoldersSheet.show(context);
                },
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Rescan Button
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.brandPurple,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text(
                  'Rescan Music Library',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                onPressed: () {
                  ref.invalidate(allSongsProvider);
                  ref.invalidate(allAlbumsProvider);
                  ref.invalidate(allArtistsProvider);
                  ref.invalidate(allGenresProvider);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Rescanning local audio files...'),
                      duration: Duration(seconds: 2),
                      backgroundColor: AppColors.darkCard,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: AppConstants.appName,
      applicationVersion: 'v${AppConstants.appVersion} (${AppConstants.appBuildNumber})',
      applicationLegalese: '© 2024 APEX Music Player\nAll music belongs to their respective owners.\nAPEX plays files from your device only.',
    );
  }
}

class _SettingSection extends StatelessWidget {
  const _SettingSection({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.base,
        vertical: AppSpacing.xs,
      ),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: iconColor.withAlpha(30),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconColor, size: 22),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: AppColors.textPrimaryDark,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          color: AppColors.textSecondaryDark,
          fontSize: 12,
        ),
      ),
      trailing: trailing ??
          const Icon(Icons.chevron_right_rounded,
              color: AppColors.textTertiaryDark),
      onTap: onTap,
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.accentColor,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final activeColor = accentColor ?? AppColors.brandPurple;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 60,
          decoration: BoxDecoration(
            color: selected ? activeColor.withAlpha(40) : AppColors.darkCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? activeColor : AppColors.darkBorder,
              width: selected ? 1.5 : 0.5,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 20,
                  color: selected
                      ? activeColor
                      : AppColors.textTertiaryDark),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? activeColor
                      : AppColors.textTertiaryDark,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccentColorPicker extends StatelessWidget {
  const _AccentColorPicker({required this.ref, required this.current});
  final WidgetRef ref;
  final Color current;

  static const _colors = [
    Color(0xFF7B5CF0),
    Color(0xFFEC4899),
    Color(0xFF22D3EE),
    Color(0xFF22C55E),
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
    Color(0xFF6366F1),
    Color(0xFF0EA5E9),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: _colors.map((color) {
        final isSelected = current.toARGB32() == color.toARGB32();
        return GestureDetector(
          onTap: () => ref.read(themeProvider.notifier).setAccentColor(color),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 32,
            height: 32,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected ? Colors.white : Colors.transparent,
                width: 2,
              ),
            ),
            child: isSelected
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : null,
          ),
        );
      }).toList(),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label,
              style: const TextStyle(
                  color: AppColors.textPrimaryDark, fontSize: 15)),
        ),
        ApexSwitch(
          value: value,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _ToggleRowSimple extends StatelessWidget {
  const _ToggleRowSimple({required this.label, required this.value});
  final String label;
  final bool value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label,
              style: const TextStyle(
                  color: AppColors.textPrimaryDark, fontSize: 15)),
        ),
        ApexSwitch(
          value: value,
          onChanged: (_) {},
        ),
      ],
    );
  }
}

class _LibraryStat extends StatelessWidget {
  const _LibraryStat({required this.label, required this.count});
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count.toString(),
          style: const TextStyle(
            color: AppColors.textPrimaryDark,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondaryDark,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
