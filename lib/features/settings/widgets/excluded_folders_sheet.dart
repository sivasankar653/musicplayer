import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../library/library_provider.dart';

/// Modal sheet for managing folder exclusions from music library scanning.
class ExcludedFoldersSheet extends ConsumerStatefulWidget {
  const ExcludedFoldersSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const ExcludedFoldersSheet(),
    );
  }

  @override
  ConsumerState<ExcludedFoldersSheet> createState() =>
      _ExcludedFoldersSheetState();
}

class _ExcludedFoldersSheetState extends ConsumerState<ExcludedFoldersSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() => _filter = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isFolderExcluded(String folderPath, Set<String> excludedSet) {
    final normPath = folderPath.replaceAll('\\', '/').toLowerCase();
    final noSpacePath = normPath.replaceAll(' ', '');

    for (final ex in excludedSet) {
      if (ex.trim().isEmpty) continue;
      final normEx = ex.replaceAll('\\', '/').toLowerCase().trim();
      final cleanEx =
          normEx.endsWith('/') ? normEx.substring(0, normEx.length - 1) : normEx;
      final noSpaceEx = cleanEx.replaceAll(' ', '');

      // 1. Direct path or prefix match (with exact spacing)
      if (normPath == cleanEx || normPath.startsWith('$cleanEx/')) {
        return true;
      }

      // 2. Space-insensitive path or prefix match (e.g. "WhatsApp old" vs "WhatsAppold")
      if (noSpacePath == noSpaceEx || noSpacePath.startsWith('$noSpaceEx/')) {
        return true;
      }

      // 3. Folder name or partial path match
      if (!cleanDirContainsSlash(cleanEx)) {
        final segments = normPath.split('/');
        final dirSegments = normPath.contains('.') && segments.length > 1
            ? segments.sublist(0, segments.length - 1)
            : segments;
        if (dirSegments.contains(cleanEx) ||
            dirSegments.any((s) => s.replaceAll(' ', '') == noSpaceEx)) {
          return true;
        }
      } else {
        if (normPath.contains('/$cleanEx/') ||
            normPath.endsWith('/$cleanEx') ||
            noSpacePath.contains('/$noSpaceEx/') ||
            noSpacePath.endsWith('/$noSpaceEx')) {
          return true;
        }
      }
    }
    return false;
  }

  bool cleanDirContainsSlash(String dir) => dir.contains('/');

  void _showAddCustomFolderDialog() {
    final pathController = TextEditingController();
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1B1B26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Exclude Custom Folder Path',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter a directory path or folder name to hide (e.g. "WhatsApp Audio", "Recordings"):',
              style: TextStyle(color: AppColors.textSecondaryDark, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pathController,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'e.g. /storage/emulated/0/Recordings',
                hintStyle: const TextStyle(color: AppColors.textTertiaryDark, fontSize: 13),
                filled: true,
                fillColor: AppColors.darkCard,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.darkBorder),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondaryDark)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandPurple,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              final text = pathController.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(dCtx);
                await ref.read(excludedFoldersProvider.notifier).excludeFolder(text);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Excluded "$text" from library'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            child: const Text('Exclude Folder'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final discoveredAsync = ref.watch(discoveredFoldersProvider);
    final excludedAsync = ref.watch(excludedFoldersProvider);
    final excludedSet = (excludedAsync.value ?? <String>[]).toSet();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88 +
            (bottomInset > 0 ? 80 : 0),
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF141420),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
            top: BorderSide(color: AppColors.darkBorder, width: 0.8)),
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
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Manage Excluded Folders',
                        style: TextStyle(
                          color: AppColors.textPrimaryDark,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        excludedSet.isEmpty
                            ? 'Toggle folders to hide them from library scanning'
                            : '${excludedSet.length} folder(s) hidden from library',
                        style: const TextStyle(
                          color: AppColors.textSecondaryDark,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (excludedSet.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      await ref.read(excludedFoldersProvider.notifier).clearAll();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Unhid all folders'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                    child: const Text('Unhide All',
                        style: TextStyle(color: AppColors.brandCyan)),
                  ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.textSecondaryDark),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Search & Add custom button row
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.darkCard,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.darkBorder),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search_rounded,
                            color: AppColors.textTertiaryDark, size: 18),
                        hintText: 'Filter folders...',
                        hintStyle: TextStyle(
                            color: AppColors.textTertiaryDark, fontSize: 13),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Add custom folder path',
                  icon: const Icon(Icons.add_circle_outline_rounded,
                      color: AppColors.brandPurple),
                  onPressed: _showAddCustomFolderDialog,
                ),
              ],
            ),
          ),

          const Divider(color: AppColors.darkBorder, height: 1),

          // Folder list
          Expanded(
            child: discoveredAsync.when(
              data: (folders) {
                final filtered = folders.where((f) {
                  if (_filter.isEmpty) return true;
                  final name = (f['name'] as String).toLowerCase();
                  final path = (f['path'] as String).toLowerCase();
                  return name.contains(_filter) || path.contains(_filter);
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.folder_open_rounded,
                            color: AppColors.textTertiaryDark, size: 48),
                        const SizedBox(height: 12),
                        Text(
                          _filter.isNotEmpty
                              ? 'No folders match "$_filter"'
                              : 'No music folders discovered yet',
                          style: const TextStyle(
                              color: AppColors.textSecondaryDark, fontSize: 14),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(8, 8, 8, bottomInset + 20),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) =>
                      const Divider(color: Colors.white10, height: 1, indent: 64),
                  itemBuilder: (context, index) {
                    final folder = filtered[index];
                    final path = folder['path'] as String;
                    final name = folder['name'] as String;
                    final count = folder['count'] as int;
                    final isDirectlyExcluded = excludedSet.contains(path) ||
                        excludedSet.contains(path.replaceAll('\\', '/'));
                    final isExcluded =
                        isDirectlyExcluded || _isFolderExcluded(path, excludedSet);
                    final isExcludedByParent = isExcluded && !isDirectlyExcluded;

                    return ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: isExcluded
                              ? Colors.redAccent.withAlpha(25)
                              : AppColors.brandCyan.withAlpha(25),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isExcluded
                              ? Icons.folder_off_rounded
                              : Icons.folder_rounded,
                          color: isExcluded
                              ? Colors.redAccent
                              : AppColors.brandCyan,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        name,
                        style: TextStyle(
                          color: isExcluded
                              ? AppColors.textTertiaryDark
                              : AppColors.textPrimaryDark,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          decoration: isExcluded
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 2),
                          // Display full entire file location without truncation
                          SelectableText(
                            path,
                            style: const TextStyle(
                              color: AppColors.textTertiaryDark,
                              fontSize: 11,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isExcluded
                                ? (isExcludedByParent
                                    ? 'Hidden (Parent folder excluded)'
                                    : 'Hidden from scanning')
                                : '$count ${count == 1 ? 'song' : 'songs'}',
                            style: TextStyle(
                              color: isExcluded
                                  ? Colors.redAccent.withAlpha(190)
                                  : AppColors.textSecondaryDark,
                              fontSize: 11.5,
                              fontWeight: isExcluded ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                      trailing: Switch(
                        value: isExcluded,
                        activeThumbColor: Colors.redAccent,
                        activeTrackColor: Colors.redAccent.withAlpha(80),
                        inactiveThumbColor: AppColors.textTertiaryDark,
                        inactiveTrackColor: AppColors.darkCard,
                        onChanged: (hidden) async {
                          if (hidden) {
                            await ref
                                .read(excludedFoldersProvider.notifier)
                                .excludeFolder(path, folderName: name);
                          } else {
                            await ref
                                .read(excludedFoldersProvider.notifier)
                                .unexcludeFolder(path);
                            // Also unexclude any parent that was excluding this folder
                            final normPath = path.replaceAll('\\', '/').toLowerCase();
                            for (final ex in excludedSet) {
                              final normEx = ex.replaceAll('\\', '/').toLowerCase().trim();
                              final cleanEx = normEx.endsWith('/') ? normEx.substring(0, normEx.length - 1) : normEx;
                              if (normPath.startsWith('$cleanEx/')) {
                                await ref.read(excludedFoldersProvider.notifier).unexcludeFolder(ex);
                              }
                            }
                          }
                        },
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppColors.brandPurple),
              ),
              error: (err, _) => Center(
                child: Text('Error loading folders: $err',
                    style: const TextStyle(color: Colors.redAccent)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
