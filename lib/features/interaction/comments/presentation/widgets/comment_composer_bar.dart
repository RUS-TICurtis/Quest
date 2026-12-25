import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/comments/data/comment_models.dart';

/// Sticky keyboard-aware comment composer with reply banner, quick-emoji strip,
/// viewer avatar, and locked-post read-only fallback.
class CommentComposerBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isLocked;
  final bool isPosting;
  final CommentItem? replyTarget;
  final String viewerName;
  final String? viewerAvatarUrl;
  final VoidCallback onCancelReply;
  final VoidCallback onSubmit;

  const CommentComposerBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isLocked,
    required this.isPosting,
    required this.replyTarget,
    required this.viewerName,
    this.viewerAvatarUrl,
    required this.onCancelReply,
    required this.onSubmit,
  });

  static const _quickEmojis = ['🔥', '❤️', '👏', '🎯', '💯', '🙌'];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (isLocked) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.border, width: 1)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons.lock, size: 15, color: colors.textMuted),
            const SizedBox(width: 8),
            Text(
              'Comments are locked on this post',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Active reply banner
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          child: replyTarget == null
              ? const SizedBox.shrink()
              : Container(
                  key: ValueKey('reply_${replyTarget!.id}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 7,
                  ),
                  color: colors.background,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Replying to ${replyTarget!.displayHandle}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Cancel reply',
                        child: GestureDetector(
                          onTap: onCancelReply,
                          child: Icon(
                            LucideIcons.x,
                            size: 16,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),

        // Quick emoji strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          color: colors.background,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: _quickEmojis.map((emoji) {
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  final current = controller.text;
                  controller.text =
                      current.isEmpty ? emoji : '$current $emoji';
                  controller.selection = TextSelection.fromPosition(
                    TextPosition(offset: controller.text.length),
                  );
                  focusNode.requestFocus();
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(emoji, style: const TextStyle(fontSize: 20)),
                ),
              );
            }).toList(),
          ),
        ),

        // Input row
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(top: BorderSide(color: colors.border, width: 1)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: AppAvatar(
                  name: viewerName,
                  avatarUrl: viewerAvatarUrl,
                  radius: 15,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Focus(
                  onKeyEvent: (node, event) {
                    final isDesktopOrWeb = kIsWeb ||
                        defaultTargetPlatform == TargetPlatform.windows ||
                        defaultTargetPlatform == TargetPlatform.macOS ||
                        defaultTargetPlatform == TargetPlatform.linux;
                    if (!isDesktopOrWeb || event is! KeyDownEvent) {
                      return KeyEventResult.ignored;
                    }
                    final isEnter =
                        event.logicalKey == LogicalKeyboardKey.enter ||
                            event.logicalKey ==
                                LogicalKeyboardKey.numpadEnter;
                    if (isEnter && !HardwareKeyboard.instance.isShiftPressed) {
                      if (controller.text.trim().isNotEmpty && !isPosting) {
                        onSubmit();
                      }
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 2200,
                    buildCounter: (_, {
                      required int currentLength,
                      required bool isFocused,
                      int? maxLength,
                    }) {
                      if (currentLength < 2000) return null;
                      return Text(
                        '$currentLength/$maxLength',
                        style: TextStyle(
                          color: currentLength >= 2200
                              ? colors.crimson
                              : colors.textMuted,
                          fontSize: 11,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      );
                    },
                    style: TextStyle(color: colors.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: replyTarget != null
                          ? 'Reply to ${replyTarget!.displayHandle}…'
                          : 'Add a comment…',
                      hintStyle:
                          TextStyle(color: colors.textMuted, fontSize: 14),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSubmit(),
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, _) {
                  final canSend = value.text.trim().isNotEmpty && !isPosting;
                  return Semantics(
                    button: true,
                    label: 'Send comment',
                    child: IconButton(
                      icon: isPosting
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.questBlue,
                              ),
                            )
                          : Icon(
                              LucideIcons.send,
                              color: canSend
                                  ? colors.questBlue
                                  : colors.textMuted.withValues(alpha: 0.4),
                            ),
                      onPressed: canSend ? onSubmit : null,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
