import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_share_sheet.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class IncomingFriendQuest {
  final String threadId;
  final String senderName;
  final String? senderAvatarUrl;
  final String questText;
  final String time;

  const IncomingFriendQuest({
    required this.threadId,
    required this.senderName,
    this.senderAvatarUrl,
    required this.questText,
    required this.time,
  });
}

/// Extracts incoming friend-quest challenges from loaded chat threads.
List<IncomingFriendQuest> extractIncomingQuests(List<ChatThread> threads) {
  final results = <IncomingFriendQuest>[];
  for (final thread in threads) {
    for (final msg in thread.messages) {
      if (!msg.isMe && msg.text.startsWith('🎯 Friend quest:')) {
        final clean = msg.text.replaceFirst('🎯 Friend quest:', '').trim();
        if (clean.isNotEmpty) {
          results.add(
            IncomingFriendQuest(
              threadId: thread.id,
              senderName: thread.name,
              senderAvatarUrl: thread.avatarUrl,
              questText: clean,
              time: msg.time,
            ),
          );
        }
      }
    }
  }
  return results.reversed.toList();
}

/// Live Inbox tab for Quest HQ showing received friend quests with 1-tap open
/// in chat and share actions.
class QuestHqInboxTab extends StatelessWidget {
  final List<IncomingFriendQuest> quests;

  const QuestHqInboxTab({super.key, required this.quests});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (quests.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.inbox, size: 32, color: colors.textMuted),
              const SizedBox(height: 10),
              Text(
                'No quests yet.',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Quests friends send you appear here.',
                style: TextStyle(color: colors.textMuted, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: quests.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        indent: 72,
        thickness: 0.5,
        color: colors.border.withValues(alpha: 0.45),
      ),
      itemBuilder: (context, index) {
        final item = quests[index];
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: AppAvatar(
            name: item.senderName,
            avatarUrl: item.senderAvatarUrl,
            radius: 22,
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  item.senderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                item.time,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              item.questText,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 14,
                height: 1.35,
              ),
            ),
          ),
          trailing: IconButton(
            tooltip: 'Share',
            icon: Icon(LucideIcons.share2, size: 18, color: colors.textMuted),
            onPressed: () => QuestHqShareSheet.show(
              context: context,
              questText: item.questText,
            ),
          ),
          onTap: () {
            HapticFeedback.selectionClick();
            context.push('/connect/${item.threadId}');
          },
        );
      },
    );
  }
}
