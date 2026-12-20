import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';

/// Per-message status registry so receipt tick updates (`sent` -> `delivered` -> `read`)
/// repaint only the tiny 13px tick icon without rebuilding the surrounding bubble.
class MessageStatusRegistry {
  MessageStatusRegistry._();

  static final Map<String, ValueNotifier<MessageStatus?>> _notifiers = {};

  static ValueNotifier<MessageStatus?> notifierFor(
    String messageId, [
    MessageStatus? initialStatus,
  ]) {
    final existing = _notifiers[messageId];
    if (existing != null) {
      if (initialStatus != null && existing.value != initialStatus) {
        existing.value = initialStatus;
      }
      return existing;
    }
    return _notifiers[messageId] = ValueNotifier<MessageStatus?>(initialStatus);
  }

  static void update(String messageId, MessageStatus status) {
    final existing = _notifiers[messageId];
    if (existing != null) {
      existing.value = status;
    } else {
      _notifiers[messageId] = ValueNotifier<MessageStatus?>(status);
    }
  }

  static void disposeMessage(String messageId) {
    _notifiers.remove(messageId)?.dispose();
  }
}

/// Standalone receipt tick widget that listens only to its own [messageId]
/// status notifier (or renders [fallbackStatus] when no id is supplied).
class MessageStatusTick extends StatelessWidget {
  final String? messageId;
  final MessageStatus? fallbackStatus;
  final double size;

  const MessageStatusTick({
    super.key,
    this.messageId,
    this.fallbackStatus,
    this.size = 13,
  });

  Widget _buildIcon(BuildContext context, MessageStatus? status) {
    if (status == null) return const SizedBox.shrink();
    return Icon(
      status == MessageStatus.read || status == MessageStatus.delivered
          ? LucideIcons.checkCheck
          : status == MessageStatus.sent
              ? LucideIcons.check
              : status == MessageStatus.pending
                  ? LucideIcons.clock
                  : LucideIcons.circleAlert,
      size: size,
      color: status == MessageStatus.error
          ? context.colors.crimson
          : status == MessageStatus.read
              ? context.colors.skyBlue
              : Colors.white.withValues(alpha: 0.7),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = messageId;
    if (id == null || id.isEmpty) {
      return _buildIcon(context, fallbackStatus);
    }
    return ValueListenableBuilder<MessageStatus?>(
      valueListenable: MessageStatusRegistry.notifierFor(id, fallbackStatus),
      builder: (ctx, status, _) => _buildIcon(ctx, status ?? fallbackStatus),
    );
  }
}
