import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/satin_modal_dialog.dart';

enum DeleteChatActionType {
  cancel,
  clearHistory,
  deleteChat,
}

class DeleteChatDecision {
  final DeleteChatActionType action;
  final bool deleteForBoth;

  const DeleteChatDecision({
    required this.action,
    this.deleteForBoth = false,
  });

  static const cancelled = DeleteChatDecision(
    action: DeleteChatActionType.cancel,
  );
}

/// Telegram-style context-aware chat deletion dialog:
/// - 1-on-1 DM: 40dp avatar + `"Also delete for [Name]"` checkbox.
/// - Group / Channel: `"Clear history"` vs. `"Delete and leave"`.
/// - Batch selection (`threads.length > 1`): concise multi-chat confirmation.
/// - System rooms (`pocket` / `ai_coach`): `"Clear history"` only.
class DeleteChatDialog extends StatefulWidget {
  final List<ChatThread> threads;
  final String? currentUserAvatarUrl;

  const DeleteChatDialog({
    super.key,
    required this.threads,
    this.currentUserAvatarUrl,
  });

  static Future<DeleteChatDecision> show(
    BuildContext context, {
    required List<ChatThread> threads,
    String? currentUserAvatarUrl,
  }) async {
    if (threads.isEmpty) return DeleteChatDecision.cancelled;
    final res = await showSatinModalDialog<DeleteChatDecision>(
      context: context,
      maxWidth: 360,
      barrierLabel: 'Dismiss delete confirmation',
      builder: (_) => DeleteChatDialog(
        threads: threads,
        currentUserAvatarUrl: currentUserAvatarUrl,
      ),
    );
    return res ?? DeleteChatDecision.cancelled;
  }

  @override
  State<DeleteChatDialog> createState() => _DeleteChatDialogState();
}

class _DeleteChatDialogState extends State<DeleteChatDialog> {
  bool _deleteForBoth = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isBatch = widget.threads.length > 1;
    final single = widget.threads.first;
    final isSystemRoom = !isBatch &&
        (single.id == 'pocket' || single.id == 'ai_coach' || single.isAiCoach);
    final isGroupOrChannel =
        !isBatch && !isSystemRoom && (single.isGroup || single.isChannel);
    final isDirectDm = !isBatch && !isSystemRoom && !isGroupOrChannel;

    final resolvedAvatar = single.id == 'pocket'
        ? (widget.currentUserAvatarUrl ?? single.avatarUrl)
        : single.avatarUrl;

    final String titleText;
    final String bodyText;
    if (isBatch) {
      titleText = 'Delete ${widget.threads.length} chats?';
      bodyText =
          'This removes the selected conversations from your chat list.';
    } else if (isSystemRoom) {
      titleText = 'Clear ${single.name}?';
      bodyText =
          'All messages inside ${single.name} on this device will be cleared.';
    } else if (isGroupOrChannel) {
      final kind = single.isChannel ? 'channel' : 'group';
      titleText = single.name;
      bodyText =
          'You can clear local message history or leave this $kind completely.';
    } else {
      titleText = 'Delete chat';
      bodyText =
          'Are you sure you want to delete your chat history with ${single.name}?';
    }

    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.border),
      ),
      title: Row(
        children: [
          if (!isBatch) ...[
            AppAvatar(
              name: single.name,
              avatarUrl: resolvedAvatar,
              radius: 20,
            ),
            const SizedBox(width: 12),
          ] else ...[
            Icon(LucideIcons.trash2, color: colors.crimson, size: 20),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              titleText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bodyText,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 14,
              height: 1.38,
            ),
          ),
          if (isDirectDm) ...[
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _deleteForBoth = !_deleteForBoth);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: Checkbox(
                        value: _deleteForBoth,
                        activeColor: colors.crimson,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          setState(() => _deleteForBoth = v ?? false);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Also delete for ${single.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      actionsAlignment: MainAxisAlignment.end,
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(DeleteChatDecision.cancelled),
          child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
        ),
        if (isSystemRoom)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.crimson,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              HapticFeedback.mediumImpact();
              Navigator.of(context).pop(
                const DeleteChatDecision(
                  action: DeleteChatActionType.clearHistory,
                ),
              );
            },
            child: const Text(
              'Clear history',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          )
        else if (isGroupOrChannel) ...[
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop(
                const DeleteChatDecision(
                  action: DeleteChatActionType.clearHistory,
                ),
              );
            },
            child: Text(
              'Clear history',
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.crimson,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.of(context).pop(
                const DeleteChatDecision(
                  action: DeleteChatActionType.deleteChat,
                ),
              );
            },
            child: Text(
              single.isChannel ? 'Leave channel' : 'Delete and leave',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ] else
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.crimson,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.of(context).pop(
                DeleteChatDecision(
                  action: DeleteChatActionType.deleteChat,
                  deleteForBoth: _deleteForBoth,
                ),
              );
            },
            child: const Text(
              'Delete chat',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}
