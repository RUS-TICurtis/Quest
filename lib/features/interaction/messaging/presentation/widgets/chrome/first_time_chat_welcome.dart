import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';

/// Clean, Telegram-style empty-chat greeting card shown before the first message.
/// - 1-on-1 chats: frosted card with title, subtitle, and a large tappable greeting sticker.
/// - Self-chat (`My Pocket`): bookmark icon + short bullet list.
class FirstTimeChatWelcome extends StatefulWidget {
  final String peerName;
  final bool isAiGuide;
  final bool isSelfPocket;
  final ValueChanged<String> onSendGreeting;

  const FirstTimeChatWelcome({
    super.key,
    required this.peerName,
    required this.isAiGuide,
    this.isSelfPocket = false,
    required this.onSendGreeting,
  });

  @override
  State<FirstTimeChatWelcome> createState() => _FirstTimeChatWelcomeState();
}

class _FirstTimeChatWelcomeState extends State<FirstTimeChatWelcome> {
  static const _greetingQueries = [
    'hello cute',
    'hey wave',
    'hi sticker',
    'welcome wave',
    'wave hi',
  ];
  static const Duration _rotationInterval = Duration(hours: 1);
  static List<String> _cachedStickerUrls = const [];
  static DateTime? _lastFetchAt;
  static int _lastPickedHour = -1;
  String? _stickerUrl;

  @override
  void initState() {
    super.initState();
    if (!widget.isSelfPocket) {
      final now = DateTime.now();
      final isStale = _lastFetchAt == null ||
          now.difference(_lastFetchAt!) >= _rotationInterval ||
          _lastPickedHour != now.hour;
      if (_cachedStickerUrls.isNotEmpty && !isStale) {
        _stickerUrl = _pickForCurrentHour(_cachedStickerUrls, now);
      } else {
        _loadGreetingSticker(now);
      }
    }
  }

  String _pickForCurrentHour(List<String> urls, DateTime now) {
    // Rotate through the fetched pool hourly (offset by 1 so it skips the old index 0).
    final idx = (now.hour + 1) % urls.length;
    return urls[idx];
  }

  Future<void> _loadGreetingSticker(DateTime now) async {
    try {
      final service = KlipyService();
      final query = _greetingQueries[now.hour % _greetingQueries.length];
      var items = await service.search(query, stickers: true, limit: 12);
      if (items.isEmpty) {
        items = await service.getTrending(stickers: true, limit: 12);
      }
      final urls = items
          .map((e) => e.previewUrl.isNotEmpty ? e.previewUrl : e.mediaUrl)
          .where((u) => u.isNotEmpty)
          .toList(growable: false);
      if (urls.isNotEmpty) {
        _cachedStickerUrls = urls;
        _lastFetchAt = now;
        _lastPickedHour = now.hour;
        final picked = _pickForCurrentHour(urls, now);
        if (mounted) setState(() => _stickerUrl = picked);
      }
    } catch (e) {
      debugPrint('[FirstTimeChatWelcome] Klipy sticker fallback: $e');
    }
  }

  Widget _emojiFallback(AppColorsExtension colors) {
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        color: colors.questBlue.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Text(
        '👋',
        style: TextStyle(
          fontSize: 48,
          fontFamilyFallback: AppTheme.emojiFontFallback,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (widget.isSelfPocket) {
      return Center(
        child: Container(
          width: 256,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: colors.border.withValues(alpha: 0.7),
              width: 0.8,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.questBlue.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  LucideIcons.bookmark,
                  color: colors.questBlue,
                  size: 26,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'My Pocket',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              const _PocketHintRow(
                icon: LucideIcons.stickyNote,
                text: 'Notes, ideas, and reminders',
              ),
              const SizedBox(height: 6),
              const _PocketHintRow(
                icon: LucideIcons.link,
                text: 'Links, photos, and voice notes',
              ),
              const SizedBox(height: 6),
              const _PocketHintRow(
                icon: LucideIcons.forward,
                text: 'Forward messages here anytime',
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          final sticker = _stickerUrl;
          widget.onSendGreeting(
            (sticker != null && sticker.startsWith('http')) ? sticker : '👋',
          );
        },
        child: Container(
          width: 236,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: colors.border.withValues(alpha: 0.7),
              width: 0.8,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'No messages here yet...',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.isAiGuide
                    ? 'Ask ${widget.peerName} anything or tap below.'
                    : 'Send a message or tap the greeting sticker below.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: 120,
                height: 120,
                child: _stickerUrl != null
                    ? CachedNetworkImage(
                        memCacheWidth: 260,
                        imageUrl: _stickerUrl!,
                        fit: BoxFit.contain,
                        errorWidget: (_, _, _) => _emojiFallback(colors),
                      )
                    : Center(child: _emojiFallback(colors)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PocketHintRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _PocketHintRow({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(icon, size: 14, color: colors.questBlue),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12.5,
              height: 1.25,
            ),
          ),
        ),
      ],
    );
  }
}
