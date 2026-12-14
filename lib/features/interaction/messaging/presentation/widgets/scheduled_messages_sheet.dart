import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Displays pending scheduled messages for the active chat room with Send Now & Cancel.
class ScheduledMessagesSheet extends ConsumerWidget {
  final String threadId;

  const ScheduledMessagesSheet({super.key, required this.threadId});

  static Future<void> show(BuildContext context, {required String threadId}) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ScheduledMessagesSheet(threadId: threadId),
    );
  }

  String _formatWhen(DateTime dt) {
    final local = dt.toLocal();
    final hour = local.hour == 0
        ? 12
        : (local.hour > 12 ? local.hour - 12 : local.hour);
    final min = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '${local.month}/${local.day} at $hour:$min $period';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final asyncList = ref.watch(scheduledMessagesProvider(threadId));

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.textMuted.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Scheduled Messages',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            asyncList.when(
              loading: () => Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: CircularProgressIndicator(color: colors.questBlue),
                ),
              ),
              error: (_, _) => Text(
                'Could not load scheduled messages.',
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No scheduled messages. Long-press Send to schedule one.',
                      style: TextStyle(color: colors.textMuted, fontSize: 13),
                    ),
                  );
                }
                return ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: colors.border),
                    itemBuilder: (_, idx) {
                      final item = items[idx];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          item.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          _formatWhen(item.scheduledAt),
                          style: TextStyle(color: colors.textMuted, fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Send now',
                              icon: Icon(
                                LucideIcons.send,
                                size: 18,
                                color: colors.questBlue,
                              ),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(chatProvider.notifier)
                                    .sendScheduledNow(threadId, item.id);
                              },
                            ),
                            IconButton(
                              tooltip: 'Cancel',
                              icon: Icon(
                                LucideIcons.trash2,
                                size: 18,
                                color: colors.crimson,
                              ),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(chatProvider.notifier)
                                    .cancelScheduledMessage(threadId, item.id);
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
