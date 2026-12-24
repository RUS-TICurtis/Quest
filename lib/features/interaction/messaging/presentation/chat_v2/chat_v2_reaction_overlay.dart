import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/themed_emoji.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Long-press blurred reaction & action overlay for [ChatV2Screen].
class ChatV2ReactionOverlay {
  static const List<String> quickEmojis = ['❤️', '👍', '😂', '😮', '😢', '🙏'];

  static Future<void> show({
    required BuildContext context,
    required ChatMessage message,
    bool isStarred = false,
    required bool canEdit,
    required bool canPin,
    required ValueChanged<String> onReact,
    required VoidCallback onOpenEmojiPicker,
    required VoidCallback onReply,
    required VoidCallback onCopy,
    required VoidCallback onEdit,
    required VoidCallback onPin,
    VoidCallback? onStar,
    required VoidCallback onForward,
    required VoidCallback onSelect,
    required VoidCallback onDelete,
  }) async {
    HapticFeedback.mediumImpact();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.48),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogCtx, _, _) {
        final colors = dialogCtx.colors;
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: message.isMe
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    // Floating horizontal emoji reaction pill
                    Material(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(28),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: colors.border.withValues(alpha: 0.5),
                            width: 0.5,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ...quickEmojis.map(
                              (emoji) => InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  Navigator.pop(dialogCtx);
                                  onReact(emoji);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  child: ThemedEmoji(
                                    emoji: emoji,
                                    size: 26,
                                  ),
                                ),
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                Navigator.pop(dialogCtx);
                                onOpenEmojiPicker();
                              },
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: colors.textPrimary
                                      .withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  LucideIcons.plus,
                                  size: 16,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Elevated message preview pill
                    Material(
                      color: message.isMe ? colors.questBlue : colors.surface,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          message.text.isNotEmpty
                              ? message.text
                              : message.type.name,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: message.isMe
                                ? Colors.white
                                : colors.textPrimary,
                            fontSize: 15,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Compact action menu
                    Material(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: 230,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: colors.border.withValues(alpha: 0.5),
                            width: 0.5,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ActionRow(
                              icon: LucideIcons.reply,
                              label: 'Reply',
                              onTap: () {
                                Navigator.pop(dialogCtx);
                                onReply();
                              },
                            ),
                            if (message.text.isNotEmpty)
                              _ActionRow(
                                icon: LucideIcons.copy,
                                label: 'Copy',
                                onTap: () {
                                  Navigator.pop(dialogCtx);
                                  onCopy();
                                },
                              ),
                            if (canEdit)
                              _ActionRow(
                                icon: LucideIcons.pencil,
                                label: 'Edit',
                                onTap: () {
                                  Navigator.pop(dialogCtx);
                                  onEdit();
                                },
                              ),
                            if (canPin)
                              _ActionRow(
                                icon: LucideIcons.pin,
                                label: message.isPinned ? 'Unpin' : 'Pin',
                                onTap: () {
                                  Navigator.pop(dialogCtx);
                                  onPin();
                                },
                              ),
                            if (onStar != null)
                              _ActionRow(
                                icon: LucideIcons.star,
                                label: isStarred ? 'Unstar' : 'Star',
                                onTap: () {
                                  Navigator.pop(dialogCtx);
                                  onStar();
                                },
                              ),
                            _ActionRow(
                              icon: LucideIcons.forward,
                              label: 'Forward',
                              onTap: () {
                                Navigator.pop(dialogCtx);
                                onForward();
                              },
                            ),
                            _ActionRow(
                              icon: LucideIcons.circleCheck,
                              label: 'Select',
                              onTap: () {
                                Navigator.pop(dialogCtx);
                                onSelect();
                              },
                            ),
                            Divider(
                              height: 0.5,
                              thickness: 0.5,
                              color: colors.border.withValues(alpha: 0.45),
                            ),
                            _ActionRow(
                              icon: LucideIcons.trash2,
                              label: 'Delete',
                              color: colors.crimson,
                              onTap: () {
                                Navigator.pop(dialogCtx);
                                onDelete();
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;

  const _ActionRow({
    required this.icon,
    required this.label,
    this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = color ?? colors.textPrimary;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
