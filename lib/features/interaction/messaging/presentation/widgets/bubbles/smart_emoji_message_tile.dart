import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:quest/core/emoji/noto_emoji_service.dart';
import 'package:quest/core/widgets/fluent_3d_emoji.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/domain/emoji_message_helper.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';

/// Renders emoji-only messages with WhatsApp-style rules:
/// - **1 emoji alone**: no chat bubble chrome, jumbo 52–56sp (or Lottie with
///   smooth pulsing Flutter fallback if asset is missing), floating dark timestamp pill.
/// - **2–3 emojis alone**: standard `BubbleContainer` with larger 32sp / 28sp glyphs.
class SmartEmojiMessageTile extends StatelessWidget {
  final String text;
  final EmojiAnalysisResult analysis;
  final String messageId;
  final bool isMe;
  final String time;
  final MessageStatus status;
  final MessageGroupPosition groupPosition;
  final List<BubbleReaction> reactions;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final void Function(String emoji)? onReactionTap;

  const SmartEmojiMessageTile({
    super.key,
    required this.text,
    required this.analysis,
    required this.messageId,
    required this.isMe,
    required this.time,
    required this.status,
    required this.groupPosition,
    this.reactions = const [],
    this.onTap,
    this.onLongPress,
    this.onDoubleTap,
    this.onReactionTap,
  });

  @override
  Widget build(BuildContext context) {
    final fallbackFonts = NotoEmojiService.fontFamilyFallback;

    // 2–3 emojis stay INSIDE a standard chat bubble at larger sizes.
    if (analysis.hasBubble) {
      return BubbleContainer(
        isMe: isMe,
        position: groupPosition,
        reactions: reactions,
        onTap: onTap,
        onLongPress: onLongPress,
        onDoubleTap: onDoubleTap,
        onReactionTap: onReactionTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Column(
            crossAxisAlignment:
                isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: text
                    .trim()
                    .characters
                    .where((c) => c.trim().isNotEmpty)
                    .map(
                      (c) => Fluent3dEmoji(
                        emoji: c,
                        size: analysis.fontSize + 4,
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 2),
              BubbleMetaRow(
                time: time,
                isMe: isMe,
                status: status,
                messageId: messageId,
              ),
            ],
          ),
        ),
      );
    }

    // 1 emoji alone: NO chat bubble chrome.
    final Widget emojiWidget =
        analysis.mode == MessageRenderMode.animatedLottie &&
                analysis.lottieAssetPath != null
            ? SizedBox(
                width: 108,
                height: 108,
                child: Lottie.asset(
                  analysis.lottieAssetPath!,
                  repeat: true,
                  fit: BoxFit.contain,
                  errorBuilder: (ctx, error, stack) => _PulsingFallbackEmoji(
                    emoji: text.trim(),
                    fontSize: analysis.fontSize,
                    fontFamilyFallback: fallbackFonts,
                  ),
                ),
              )
            : Fluent3dEmoji(
                emoji: text.trim(),
                size: analysis.fontSize + 8,
              );

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(
          top: 4,
          bottom: 6,
          left: isMe ? 48 : 12,
          right: isMe ? 12 : 48,
        ),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: onTap,
              onDoubleTap: onDoubleTap,
              onLongPress: onLongPress,
              child: emojiWidget,
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
              ),
              child: BubbleMetaRow(
                time: time,
                isMe: isMe,
                status: status,
                messageId: messageId,
                textColor: Colors.white,
              ),
            ),
            if (reactions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: reactions.map((r) {
                    return GestureDetector(
                      onTap: () => onReactionTap?.call(r.emoji),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${r.emoji} ${r.count}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontFamilyFallback: fallbackFonts,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PulsingFallbackEmoji extends StatefulWidget {
  final String emoji;
  final double fontSize;
  final List<String>? fontFamilyFallback;

  const _PulsingFallbackEmoji({
    required this.emoji,
    required this.fontSize,
    this.fontFamilyFallback,
  });

  @override
  State<_PulsingFallbackEmoji> createState() => _PulsingFallbackEmojiState();
}

class _PulsingFallbackEmojiState extends State<_PulsingFallbackEmoji>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  late final Animation<double> _scale = Tween<double>(begin: 0.92, end: 1.12)
      .animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ScaleTransition(
        scale: _scale,
        child: Text(
          widget.emoji,
          style: TextStyle(
            fontSize: widget.fontSize,
            height: 1.1,
            fontFamilyFallback: widget.fontFamilyFallback,
          ),
        ),
      ),
    );
  }
}
