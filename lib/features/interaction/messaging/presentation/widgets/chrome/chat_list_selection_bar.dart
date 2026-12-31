import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Telegram-style contextual multi-select action bar shown at the top of the
/// chat list when one or more conversations are selected.
class ChatListSelectionBar extends StatelessWidget {
  final int selectedCount;
  final bool allPinned;
  final bool allMuted;
  final bool anyUnread;
  final bool canArchive;
  final bool isArchivedContext;
  final VoidCallback onClearSelection;
  final VoidCallback? onSelectAll;
  final VoidCallback onBatchPin;
  final VoidCallback onBatchMute;
  final VoidCallback onBatchToggleRead;
  final VoidCallback onBatchArchive;
  final VoidCallback onBatchDelete;

  const ChatListSelectionBar({
    super.key,
    required this.selectedCount,
    required this.allPinned,
    required this.allMuted,
    required this.anyUnread,
    this.canArchive = true,
    this.isArchivedContext = false,
    required this.onClearSelection,
    this.onSelectAll,
    required this.onBatchPin,
    required this.onBatchMute,
    required this.onBatchToggleRead,
    required this.onBatchArchive,
    required this.onBatchDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(color: colors.border.withValues(alpha: 0.7)),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Cancel selection',
            icon: Icon(LucideIcons.x, color: colors.textPrimary, size: 20),
            onPressed: () {
              HapticFeedback.lightImpact();
              onClearSelection();
            },
          ),
          const SizedBox(width: 2),
          Text(
            '$selectedCount',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const Spacer(),
          if (onSelectAll != null)
            IconButton(
              tooltip: 'Select all',
              icon: Icon(
                LucideIcons.checkCheck,
                color: colors.textPrimary,
                size: 19,
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                onSelectAll!();
              },
            ),
          IconButton(
            tooltip: allPinned ? 'Unpin' : 'Pin',
            icon: Icon(
              allPinned ? LucideIcons.pinOff : LucideIcons.pin,
              color: colors.textPrimary,
              size: 19,
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              onBatchPin();
            },
          ),
          IconButton(
            tooltip: allMuted ? 'Unmute' : 'Mute',
            icon: Icon(
              allMuted ? LucideIcons.bell : LucideIcons.bellOff,
              color: colors.textPrimary,
              size: 19,
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              onBatchMute();
            },
          ),
          IconButton(
            tooltip: anyUnread ? 'Mark read' : 'Mark unread',
            icon: Icon(
              anyUnread ? LucideIcons.mailCheck : LucideIcons.mail,
              color: colors.textPrimary,
              size: 19,
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              onBatchToggleRead();
            },
          ),
          if (canArchive)
            IconButton(
              tooltip: isArchivedContext ? 'Unarchive' : 'Archive',
              icon: Icon(
                isArchivedContext
                    ? LucideIcons.archiveRestore
                    : LucideIcons.archive,
                color: colors.textPrimary,
                size: 19,
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                onBatchArchive();
              },
            ),
          IconButton(
            tooltip: 'Delete',
            icon: Icon(
              LucideIcons.trash2,
              color: colors.crimson,
              size: 19,
            ),
            onPressed: () {
              HapticFeedback.mediumImpact();
              onBatchDelete();
            },
          ),
        ],
      ),
    );
  }
}
