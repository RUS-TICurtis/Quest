import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
    Rect? anchorRect,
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
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.34),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, _, _) {
        final menuWidget = Material(
          type: MaterialType.transparency,
          child: ChatMessageContextMenu(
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

        if (anchorRect == null) {
          return Center(child: menuWidget);
        }

        final mq = MediaQuery.of(ctx);
        final screenH = mq.size.height;
        final safeTop = mq.padding.top + 12;
        final safeBottom = mq.padding.bottom + 12;
        // Anchor directly over/above the tapped message, clamped inside viewport.
        const estimatedMenuHeight = 320.0;
        final preferredTop = anchorRect.top - 58;
        final clampedTop = preferredTop.clamp(
          safeTop,
          (screenH - safeBottom - estimatedMenuHeight).clamp(safeTop, screenH),
        );

        return Stack(
          children: [
            Positioned(
              top: clampedTop,
              left: msg.isMe ? null : 16,
              right: msg.isMe ? 16 : null,
              child: menuWidget,
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final primaryColor = colors.questBlue;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final reactionWidth = (screenWidth * 0.70).clamp(240.0, 340.0);
    final menuWidth = (screenWidth * 0.62).clamp(210.0, 290.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Glassmorphic Emoji Quick Reactions Pill (~70% width)
        ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              width: reactionWidth,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: 0.74),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  }.take(6)).map((emoji) {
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
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: isDefault
                            ? BoxDecoration(
                                color: primaryColor.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                              )
                            : null,
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 22),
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
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.plus,
                          color: colors.textSecondary,
                          size: 15,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),

        // 2. Compact Glassmorphic Action Card
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              width: menuWidth,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: 0.74),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onRetry != null && msg.status == MessageStatus.error)
                    _CompactActionRow(
                      icon: LucideIcons.rotateCw,
                      label: 'Retry Send',
                      color: AppColors.crimson,
                      onTap: onRetry!,
                    ),
                  _CompactActionRow(
                    icon: LucideIcons.reply,
                    label: 'Reply',
                    color: primaryColor,
                    onTap: onReply,
                  ),
                  if (onEdit != null)
                    _CompactActionRow(
                      icon: LucideIcons.pencil,
                      label: 'Edit',
                      color: colors.textPrimary,
                      onTap: onEdit!,
                    ),
                  _CompactActionRow(
                    icon: LucideIcons.forward,
                    label: 'Forward',
                    color: colors.textPrimary,
                    onTap: onForward,
                  ),
                  _CompactActionRow(
                    icon: LucideIcons.copy,
                    label: 'Copy Text',
                    color: colors.textPrimary,
                    onTap: onCopy,
                  ),
                  _CompactActionRow(
                    icon: LucideIcons.pin,
                    label: 'Pin Message',
                    color: colors.textPrimary,
                    onTap: onPin,
                  ),
                  _CompactActionRow(
                    icon: LucideIcons.checkSquare,
                    label: 'Select',
                    color: colors.textPrimary,
                    onTap: onSelect,
                  ),
                  _CompactActionRow(
                    icon: LucideIcons.trash2,
                    label: 'Delete',
                    color: AppColors.crimson,
                    onTap: onDelete,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _CompactActionRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
