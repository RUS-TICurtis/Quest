import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';

class ChatMessageContextMenu extends StatelessWidget {
  final ChatMessage msg;
  final List<String> recentReactions;
  final String defaultReaction;
  final ValueChanged<String> onReaction;
  final ValueChanged<String>? onSetDefaultReaction;
  final VoidCallback onReply;
  final VoidCallback? onEdit;
  final VoidCallback? onRetry;
  final VoidCallback onForward;
  final VoidCallback? onMoreReactions;
  final VoidCallback onCopy;
  final VoidCallback onPin;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  const ChatMessageContextMenu({
    super.key,
    required this.msg,
    this.recentReactions = const [],
    this.defaultReaction = '❤️',
    required this.onReaction,
    this.onSetDefaultReaction,
    required this.onReply,
    this.onEdit,
    this.onRetry,
    required this.onForward,
    this.onMoreReactions,
    required this.onCopy,
    required this.onPin,
    required this.onSelect,
    required this.onDelete,
  });

  static Future<void> show({
    required BuildContext context,
    required ChatMessage msg,
    List<String> recentReactions = const [],
    String defaultReaction = '❤️',
    required ValueChanged<String> onReaction,
    ValueChanged<String>? onSetDefaultReaction,
    required VoidCallback onReply,
    VoidCallback? onEdit,
    VoidCallback? onRetry,
    required VoidCallback onForward,
    VoidCallback? onMoreReactions,
    required VoidCallback onCopy,
    required VoidCallback onPin,
    required VoidCallback onSelect,
    required VoidCallback onDelete,
  }) {
    HapticFeedback.mediumImpact();
    final colors = context.colors;
    return showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ChatMessageContextMenu(
        msg: msg,
        recentReactions: recentReactions,
        defaultReaction: defaultReaction,
        onReaction: (emoji) {
          Navigator.pop(ctx);
          onReaction(emoji);
        },
        onSetDefaultReaction: onSetDefaultReaction != null
            ? (emoji) {
                Navigator.pop(ctx);
                onSetDefaultReaction(emoji);
              }
            : null,
        onReply: () {
          Navigator.pop(ctx);
          onReply();
        },
        onEdit: onEdit != null
            ? () {
                Navigator.pop(ctx);
                onEdit();
              }
            : null,
        onRetry: onRetry != null
            ? () {
                Navigator.pop(ctx);
                onRetry();
              }
            : null,
        onForward: () {
          Navigator.pop(ctx);
          onForward();
        },
        onMoreReactions: onMoreReactions != null
            ? () {
                Navigator.pop(ctx);
                onMoreReactions();
              }
            : null,
        onCopy: () {
          Navigator.pop(ctx);
          onCopy();
        },
        onPin: () {
          Navigator.pop(ctx);
          onPin();
        },
        onSelect: () {
          Navigator.pop(ctx);
          onSelect();
        },
        onDelete: () {
          Navigator.pop(ctx);
          onDelete();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final primaryColor = colors.questBlue;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Emoji Quick Reactions Bar
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            margin: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                ...(<String>{
                  ...recentReactions,
                  '❤️',
                  '👍',
                  '🔥',
                  '😂',
                  '👏',
                  '🚀',
                  '🎉',
                }.take(7)).map((emoji) {
                  final isDefault = emoji == defaultReaction;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onReaction(emoji);
                    },
                    onLongPress: onSetDefaultReaction != null
                        ? () {
                            HapticFeedback.mediumImpact();
                            onSetDefaultReaction!(emoji);
                          }
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: isDefault
                          ? BoxDecoration(
                              color: primaryColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            )
                          : null,
                      child: Text(
                        emoji,
                        style: const TextStyle(fontSize: 26),
                      ),
                    ),
                  );
                }),
                if (onMoreReactions != null)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onMoreReactions!();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.plus,
                        color: colors.textSecondary,
                        size: 18,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          if (onRetry != null && msg.status == MessageStatus.error)
            ListTile(
              leading: const Icon(
                LucideIcons.rotateCw,
                color: AppColors.crimson,
              ),
              title: const Text(
                'Retry Send',
                style: TextStyle(
                  color: AppColors.crimson,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: onRetry,
            ),
          ListTile(
            leading: Icon(
              LucideIcons.reply,
              color: primaryColor,
            ),
            title: Text(
              'Reply',
              style: TextStyle(color: colors.textPrimary),
            ),
            onTap: onReply,
          ),
          if (onEdit != null)
            ListTile(
              leading: Icon(
                LucideIcons.pencil,
                color: primaryColor,
              ),
              title: Text(
                'Edit Message',
                style: TextStyle(color: colors.textPrimary),
              ),
              onTap: onEdit,
            ),
          ListTile(
            leading: Icon(LucideIcons.forward, color: colors.textSecondary),
            title: Text(
              'Forward',
              style: TextStyle(color: colors.textPrimary),
            ),
            onTap: onForward,
          ),
          ListTile(
            leading: Icon(LucideIcons.copy, color: colors.textSecondary),
            title: Text(
              'Copy Text',
              style: TextStyle(color: colors.textPrimary),
            ),
            onTap: onCopy,
          ),
          ListTile(
            leading: Icon(
              LucideIcons.pin,
              color: colors.textSecondary,
            ),
            title: Text(
              'Pin Message',
              style: TextStyle(color: colors.textPrimary),
            ),
            onTap: onPin,
          ),
          ListTile(
            leading: Icon(
              LucideIcons.circleCheck,
              color: colors.textSecondary,
            ),
            title: Text(
              'Select',
              style: TextStyle(color: colors.textPrimary),
            ),
            onTap: onSelect,
          ),
          ListTile(
            leading: const Icon(
              LucideIcons.trash2,
              color: AppColors.crimson,
            ),
            title: const Text(
              'Delete',
              style: TextStyle(color: AppColors.crimson),
            ),
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}
