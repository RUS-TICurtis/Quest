import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:quest/core/emoji/fluent_3d_sprite_atlas.dart';
import 'package:quest/core/widgets/themed_emoji.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/domain/emoji_message_helper.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';

/// Renders emoji-only messages with WhatsApp-style rules:
/// - **1 emoji alone**: no chat bubble chrome, jumbo 52–56sp (or Lottie with
///   smooth pulsing Flutter fallback if asset is missing), floating dark timestamp pill.
/// - **2–3 emojis alone**: standard `BubbleContainer` with larger 32sp / 28sp glyphs.
class SmartEmojiMessageTile extends ConsumerWidget {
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

  static String _hexUnderscore(String emoji) => emoji.runes
      .where((r) => r != 0xFE0F)
      .map((r) => r.toRadixString(16).toLowerCase())
      .join('_');

  static Future<LottieComposition?> _decodeTgs(List<int> bytes) async {
    try {
      final decoded = kIsWeb ? bytes : gzip.decode(bytes);
      return await LottieComposition.fromBytes(Uint8List.fromList(decoded));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in text
                      .trim()
                      .characters
                      .where((c) => c.trim().isNotEmpty)
                      .toList()
                      .asMap()
                      .entries) ...[
                    if (entry.key > 0) const SizedBox(width: 4),
                    ThemedEmoji(
                      emoji: entry.value,
                      size: analysis.fontSize + 4,
                    ),
                  ],
                ],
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
    final trimmed = text.trim();
    final tgsHex = _hexUnderscore(trimmed);
    final atlas = ref.watch(fluent3dSpriteAtlasProvider).value;
    final hasBundledTgs =
        !kIsWeb && (atlas?.hasBundledLottie(tgsHex) ?? false);
    final Widget emojiWidget = hasBundledTgs
        ? SizedBox(
            width: 108,
            height: 108,
            child: Lottie.asset(
              'assets/emojis/lottie/$tgsHex.tgs',
              decoder: _decodeTgs,
              repeat: true,
              fit: BoxFit.contain,
              errorBuilder: (ctx, error, stack) => _PulsingFallbackEmoji(
                emoji: trimmed,
                fontSize: analysis.fontSize,
              ),
            ),
          )
        : (analysis.mode == MessageRenderMode.animatedLottie &&
                analysis.lottieAssetPath != null
            ? SizedBox(
                width: 108,
                height: 108,
                child: Lottie.asset(
                  analysis.lottieAssetPath!,
                  repeat: true,
                  fit: BoxFit.contain,
                  errorBuilder: (ctx, error, stack) => _PulsingFallbackEmoji(
                    emoji: trimmed,
                    fontSize: analysis.fontSize,
                  ),
                ),
              )
            : ThemedEmoji(
                emoji: trimmed,
                size: analysis.fontSize + 8,
              ));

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
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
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

  const _PulsingFallbackEmoji({
    required this.emoji,
    required this.fontSize,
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
          ),
        ),
      ),
    );
  }
}
