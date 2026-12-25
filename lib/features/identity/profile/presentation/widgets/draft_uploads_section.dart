import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/utils/time_utils.dart';
import 'package:quest/features/interaction/create/data/draft_uploads_provider.dart';
import 'package:quest/features/interaction/create/data/models/draft_upload_item.dart';

/// Displays persisted offline fallbacks & saved drafts with Retry, Edit, and Delete actions.
class DraftUploadsSection extends ConsumerStatefulWidget {
  final List<DraftUploadItem> items;

  const DraftUploadsSection({
    super.key,
    required this.items,
  });

  @override
  ConsumerState<DraftUploadsSection> createState() =>
      _DraftUploadsSectionState();
}

class _DraftUploadsSectionState extends ConsumerState<DraftUploadsSection> {
  final Set<String> _busyIds = {};
  bool _isRetryingAll = false;

  Future<void> _publishOne(DraftUploadItem item) async {
    if (_busyIds.contains(item.id)) return;
    HapticFeedback.lightImpact();
    setState(() => _busyIds.add(item.id));
    final ok = await ref.read(draftUploadsProvider.notifier).publishDraft(item.id);
    if (!mounted) return;
    setState(() => _busyIds.remove(item.id));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Published!' : 'Couldn\'t publish yet.'),
        backgroundColor: ok ? AppColors.emerald : context.colors.crimson,
      ),
    );
  }

  Future<void> _retryAll() async {
    if (_isRetryingAll) return;
    HapticFeedback.lightImpact();
    setState(() => _isRetryingAll = true);
    final count =
        await ref.read(draftUploadsProvider.notifier).publishAllPending();
    if (!mounted) return;
    setState(() => _isRetryingAll = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count > 0 ? 'Published $count upload${count == 1 ? '' : 's'}.' : 'Nothing published yet.',
        ),
        backgroundColor: count > 0 ? AppColors.emerald : context.colors.questBlue,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    final hasRetryable = widget.items.any((e) => e.status != DraftUploadStatus.draft);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  'Drafts & Pending',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${widget.items.length}',
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (hasRetryable)
              TextButton.icon(
                onPressed: _isRetryingAll ? null : _retryAll,
                icon: _isRetryingAll
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.upload, size: 15),
                label: const Text('Retry all'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ...widget.items.map((item) => _buildCard(colors, item)),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildCard(AppColorsExtension colors, DraftUploadItem item) {
    final isBusy = _busyIds.contains(item.id);
    final statusColor = switch (item.status) {
      DraftUploadStatus.failed => colors.crimson,
      DraftUploadStatus.pending => AppColors.gold,
      DraftUploadStatus.draft => colors.questBlue,
    };
    final statusLabel = switch (item.status) {
      DraftUploadStatus.failed => 'Failed',
      DraftUploadStatus.pending => 'Pending',
      DraftUploadStatus.draft => 'Draft',
    };
    final path = item.effectiveMediaPath;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: statusColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 58,
              height: 72,
              child: item.isImage &&
                      path != null &&
                      path.isNotEmpty &&
                      !path.startsWith('http')
                  ? Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _thumbFallback(colors, item),
                    )
                  : _thumbFallback(colors, item),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (item.isHd) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.questBlue.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          'HD',
                          style: TextStyle(
                            color: colors.questBlue,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  item.title.isNotEmpty ? item.title : 'Untitled Draft',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.errorMessage ??
                      TimeUtils.formatStoryTime(item.createdAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Publish',
            icon: isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(LucideIcons.upload, size: 18, color: colors.questBlue),
            onPressed: isBusy ? null : () => _publishOne(item),
          ),
          IconButton(
            tooltip: 'Edit',
            icon: Icon(LucideIcons.pencil, size: 18, color: colors.textSecondary),
            onPressed: () {
              HapticFeedback.lightImpact();
              context.push('/share-experience', extra: item.toPayload());
            },
          ),
          IconButton(
            tooltip: 'Delete',
            icon: Icon(LucideIcons.trash2, size: 18, color: colors.crimson),
            onPressed: () {
              HapticFeedback.mediumImpact();
              ref.read(draftUploadsProvider.notifier).removeDraft(item.id);
            },
          ),
        ],
      ),
    );
  }

  Widget _thumbFallback(AppColorsExtension colors, DraftUploadItem item) {
    return Container(
      color: colors.card,
      child: Center(
        child: Icon(
          item.isVideo
              ? LucideIcons.clapperboard
              : (item.isText ? LucideIcons.type : LucideIcons.image),
          color: colors.questBlue,
          size: 22,
        ),
      ),
    );
  }
}
