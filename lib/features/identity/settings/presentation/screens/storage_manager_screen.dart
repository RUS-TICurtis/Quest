import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/storage/quest_backup_service.dart';
import 'package:quest/core/storage/quest_garbage_collector.dart';
import 'package:quest/core/storage/quest_storage_directories.dart';
import 'package:quest/core/video/feed_video_pool.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/settings/presentation/widgets/storage_breakdown_card.dart';

/// Dedicated Storage & Local Backups management screen (`/settings/storage`).
class StorageManagerScreen extends ConsumerStatefulWidget {
  const StorageManagerScreen({super.key});

  @override
  ConsumerState<StorageManagerScreen> createState() =>
      _StorageManagerScreenState();
}

class _StorageManagerScreenState extends ConsumerState<StorageManagerScreen> {
  Map<QuestMediaCategory, int> _breakdown = const {};
  bool _isLoading = true;
  bool _isBackingUp = false;
  bool _galleryVisible = false;
  int? _lastBackupMs;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = ref.read(localStorageServiceProvider);
    final dirs = ref.read(questStorageDirectoriesProvider);
    setState(() {
      _isLoading = true;
      _galleryVisible = prefs.galleryMediaVisibility;
      _lastBackupMs = prefs.lastLocalBackupAtMs;
    });

    final breakdown = await dirs.calculateStorageBreakdown();
    if (!mounted) return;
    setState(() {
      _breakdown = breakdown;
      _isLoading = false;
    });
  }

  Future<void> _runBackup() async {
    if (_isBackingUp) return;
    HapticFeedback.mediumImpact();
    setState(() => _isBackingUp = true);

    final result =
        await ref.read(questBackupServiceProvider).createBackup(force: true);
    await _loadState();

    if (!mounted) return;
    setState(() => _isBackingUp = false);
    final colors = context.colors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.succeeded
              ? 'Local backup saved to Quest/Databases & Backups'
              : 'Local backup unavailable on this platform',
        ),
        backgroundColor: result.succeeded ? colors.emerald : colors.crimson,
      ),
    );
  }

  Future<void> _restoreBackup() async {
    HapticFeedback.mediumImpact();
    final restored =
        await ref.read(questBackupServiceProvider).restoreLatestBackup();
    await _loadState();
    if (!mounted) return;
    final colors = context.colors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          restored
              ? 'Backup restored. Restart Quest to reload restored database.'
              : 'No local backup found to restore',
        ),
        backgroundColor: restored ? colors.emerald : colors.crimson,
      ),
    );
  }

  Future<void> _clearTempCache() async {
    HapticFeedback.mediumImpact();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();

    final gc = ref.read(questGarbageCollectorProvider);
    final localDb = ref.read(localDatabaseProvider);
    ref.read(feedVideoPoolProvider.notifier).clearAll();
    final reclaimed = await gc.clearTemporaryCaches();
    await localDb.clearFeedVideoCache();
    await localDb.clearStoryCache();
    await _loadState();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Cleared temporary cache (${formatStorageBytes(reclaimed)} freed)',
        ),
        backgroundColor: context.colors.emerald,
      ),
    );
  }

  Future<void> _emptyTrash() async {
    HapticFeedback.heavyImpact();
    final reclaimed =
        await ref.read(questGarbageCollectorProvider).emptyTrash();
    await _loadState();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Trash emptied (${formatStorageBytes(reclaimed)} freed)',
        ),
        backgroundColor: context.colors.emerald,
      ),
    );
  }

  String _formatLastBackup() {
    if (_lastBackupMs == null) return 'Never backed up';
    final dt = DateTime.fromMillisecondsSinceEpoch(_lastBackupMs!);
    return 'Last backup: ${DateFormat('MMM d, y · h:mm a').format(dt)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dirs = ref.read(questStorageDirectoriesProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Storage & Backups'),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () {
            HapticFeedback.lightImpact();
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/settings');
            }
          },
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadState,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          children: [
            StorageBreakdownCard(
              breakdown: _breakdown,
              displayRootPath: dirs.displayRootPath,
              isLoading: _isLoading,
            ),
            const SizedBox(height: 22),
            _sectionLabel(context, 'Gallery Visibility'),
            _card(context, [
              SwitchListTile.adaptive(
                secondary: Icon(LucideIcons.image, color: colors.questBlue),
                value: _galleryVisible,
                activeTrackColor: colors.questBlue,
                title: Text(
                  'Show Quest Media in Gallery',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Private by default (.nomedia). Override per chat in Room Info.',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
                onChanged: (val) async {
                  HapticFeedback.selectionClick();
                  setState(() => _galleryVisible = val);
                  await ref
                      .read(localStorageServiceProvider)
                      .setGalleryMediaVisibility(val);
                },
              ),
            ]),
            const SizedBox(height: 22),
            _sectionLabel(context, 'Local Backups'),
            _card(context, [
              ListTile(
                leading: Icon(LucideIcons.databaseBackup, color: colors.emerald),
                title: Text(
                  'Back Up Now',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  _formatLastBackup(),
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
                trailing: _isBackingUp
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.emerald,
                        ),
                      )
                    : Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: _runBackup,
              ),
              Divider(height: 1, color: colors.border),
              ListTile(
                leading: Icon(LucideIcons.rotateCcw, color: colors.questBlue),
                title: Text(
                  'Restore Latest Backup',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Restores queststore.db & settings_backup.json',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: _restoreBackup,
              ),
            ]),
            const SizedBox(height: 22),
            _sectionLabel(context, 'Cleanup'),
            _card(context, [
              ListTile(
                leading: Icon(LucideIcons.eraser, color: colors.gold),
                title: Text(
                  'Clear Temporary Cache',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Clears .Thumbs, .Links, .Shared, feed & story caches',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
                trailing: Icon(LucideIcons.chevronRight, color: colors.textMuted),
                onTap: _clearTempCache,
              ),
              Divider(height: 1, color: colors.border),
              ListTile(
                leading: Icon(LucideIcons.trash2, color: colors.crimson),
                title: Text(
                  'Empty Trash',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Permanently deletes soft-deleted files in .trash (30-day auto-purge)',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
                trailing: Text(
                  formatStorageBytes(_breakdown[QuestMediaCategory.trash] ?? 0),
                  style: TextStyle(
                    color: colors.crimson,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                onTap: _emptyTrash,
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          color: context.colors.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _card(BuildContext context, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.colors.border),
      ),
      child: Column(children: children),
    );
  }
}
