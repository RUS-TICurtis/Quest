import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';

/// Telegram-style greeting card shown in empty 1:1 chats before the first message.
/// Fetches a greeting sticker from Klipy (`KlipyService`) with an emoji fallback.
class FirstTimeChatWelcome extends StatefulWidget {
  final String peerName;
  final bool isAiGuide;
  final ValueChanged<String> onSendGreeting;

  const FirstTimeChatWelcome({
    super.key,
    required this.peerName,
    required this.isAiGuide,
    required this.onSendGreeting,
  });

  @override
  State<FirstTimeChatWelcome> createState() => _FirstTimeChatWelcomeState();
}

class _FirstTimeChatWelcomeState extends State<FirstTimeChatWelcome> {
  static const _quickGreetings = ['👋', '🙌', '✨', '🔥'];
  static String? _cachedStickerUrl;
  String? _stickerUrl;

  @override
  void initState() {
    super.initState();
    _stickerUrl = _cachedStickerUrl;
    if (_stickerUrl == null) {
      _loadGreetingSticker();
    }
  }

  Future<void> _loadGreetingSticker() async {
    try {
      final service = KlipyService();
      var items = await service.search('wave hi', stickers: true, limit: 6);
      if (items.isEmpty) {
        items = await service.getTrending(stickers: true, limit: 6);
      }
      final url = items
          .map((e) => e.previewUrl.isNotEmpty ? e.previewUrl : e.mediaUrl)
          .firstWhere((u) => u.isNotEmpty, orElse: () => '');
      if (url.isNotEmpty) {
        _cachedStickerUrl = url;
        if (mounted) setState(() => _stickerUrl = url);
      }
    } catch (e) {
      debugPrint('[FirstTimeChatWelcome] Klipy sticker fallback: $e');
    }
  }

  Widget _emojiFallback(AppColorsExtension colors) {
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        color: colors.questBlue.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Text(
        '👋',
        style: TextStyle(
          fontSize: 34,
          fontFamilyFallback: AppTheme.emojiFontFallback,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final peerName = widget.peerName;
    final isAiGuide = widget.isAiGuide;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 96,
                height: 96,
                child: _stickerUrl != null
                    ? CachedNetworkImage(
                        memCacheWidth: 240,
                        imageUrl: _stickerUrl!,
                        fit: BoxFit.contain,
                        errorWidget: (_, _, _) => _emojiFallback(colors),
                      )
                    : Center(child: _emojiFallback(colors)),
              ),
              const SizedBox(height: 14),
              Text(
                'No messages here yet',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isAiGuide
                    ? 'Ask $peerName anything to get started.'
                    : 'Send a greeting to start chatting with $peerName.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  widget.onSendGreeting('Hi $peerName! 👋');
                },
                style: FilledButton.styleFrom(
                  backgroundColor: colors.questBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                ),
                icon: const Text(
                  '👋',
                  style: TextStyle(
                    fontSize: 16,
                    fontFamilyFallback: AppTheme.emojiFontFallback,
                  ),
                ),
                label: const Text(
                  'Say Hi',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: _quickGreetings.map((emoji) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onSendGreeting(emoji);
                      },
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: colors.background,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: colors.border),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          emoji,
                          style: const TextStyle(
                            fontSize: 20,
                            fontFamilyFallback: AppTheme.emojiFontFallback,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
