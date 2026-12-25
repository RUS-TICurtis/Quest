import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Compact Telegram-style Archived Chats row shown at the top of the inbox.
/// Supports swipe-left to hide above the list (revealed again by pulling down
/// past the top overscroll threshold).
class ArchivedChatsBanner extends StatelessWidget {
  final List<ChatThread> archivedThreads;
  final VoidCallback onTap;
  final VoidCallback? onHideBanner;

  const ArchivedChatsBanner({
    super.key,
    required this.archivedThreads,
    required this.onTap,
    this.onHideBanner,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final previewNames = archivedThreads.take(3).map((t) => t.name).join(', ');
    final unreadArchived =
        archivedThreads.where((t) => t.unreadCount > 0).length;

    final row = InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: colors.border.withValues(alpha: 0.5)),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: colors.border),
              ),
              child: Icon(
                LucideIcons.archive,
                color: colors.questBlue,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Archived Chats',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    previewNames,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.textMuted, fontSize: 13.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: unreadArchived > 0 ? colors.questBlue : colors.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${archivedThreads.length}',
                style: TextStyle(
                  color: unreadArchived > 0 ? Colors.white : colors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (onHideBanner == null) return row;

    return Dismissible(
      key: const ValueKey('archived_chats_banner_hide'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        HapticFeedback.mediumImpact();
        onHideBanner?.call();
        return false;
      },
      background: Container(
        color: colors.textMuted.withValues(alpha: 0.2),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Hide above list',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            Icon(LucideIcons.eyeOff, color: colors.textSecondary, size: 18),
          ],
        ),
      ),
      child: row,
    );
  }
}
