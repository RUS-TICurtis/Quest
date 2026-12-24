import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class ChatNotificationBanner extends StatefulWidget {
  const ChatNotificationBanner({super.key});

  @override
  State<ChatNotificationBanner> createState() => _ChatNotificationBannerState();
}

class _ChatNotificationBannerState extends State<ChatNotificationBanner> {
  StreamSubscription<InAppChatNotification>? _sub;
  Timer? _hideTimer;
  InAppChatNotification? _current;

  @override
  void initState() {
    super.initState();
    _sub = AppNotificationService().inAppChatStream.listen((notif) {
      if (!mounted) return;
      _hideTimer?.cancel();
      setState(() => _current = notif);
      _hideTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _current = null);
      });
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notif = _current;
    if (notif == null) return const SizedBox.shrink();
    final colors = context.colors;

    return SafeArea(
      bottom: false,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          final roomId = notif.roomId;
          setState(() => _current = null);
          if (roomId != null && roomId.isNotEmpty) {
            final target = '/connect/$roomId';
            if (GoRouterState.of(context).uri.toString() != target) {
              context.push(target);
            }
          }
        },
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.questBlue.withValues(alpha: 0.35),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: colors.questBlue.withValues(alpha: 0.16),
                child: Icon(
                  LucideIcons.messageCircle,
                  size: 18,
                  color: colors.questBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      notif.senderName,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      notif.preview,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                icon: Icon(LucideIcons.x, size: 16, color: colors.textMuted),
                onPressed: () => setState(() => _current = null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
