import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Lightweight summary of a past Cortex AI Coach conversation persisted in Drift.
class CortexSessionSummary {
  final String sessionId;
  final String title;
  final String preview;
  final String timeLabel;
  final int messageCount;

  const CortexSessionSummary({
    required this.sessionId,
    required this.title,
    required this.preview,
    required this.timeLabel,
    required this.messageCount,
  });
}

/// Bottom sheet displaying past Cortex conversations with 1-tap "New Chat",
/// tap-to-resume, and delete controls.
class CortexHistorySheet extends StatelessWidget {
  final List<CortexSessionSummary> sessions;
  final VoidCallback onStartNewChat;
  final ValueChanged<String> onSelectSession;
  final ValueChanged<String> onDeleteSession;

  const CortexHistorySheet({
    super.key,
    required this.sessions,
    required this.onStartNewChat,
    required this.onSelectSession,
    required this.onDeleteSession,
  });

  static Future<void> show({
    required BuildContext context,
    required List<CortexSessionSummary> sessions,
    required VoidCallback onStartNewChat,
    required ValueChanged<String> onSelectSession,
    required ValueChanged<String> onDeleteSession,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => CortexHistorySheet(
        sessions: sessions,
        onStartNewChat: () {
          Navigator.pop(ctx);
          onStartNewChat();
        },
        onSelectSession: (id) {
          Navigator.pop(ctx);
          onSelectSession(id);
        },
        onDeleteSession: (id) {
          Navigator.pop(ctx);
          onDeleteSession(id);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: colors.textMuted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Icon(LucideIcons.sparkles, color: colors.questBlue, size: 19),
                  const SizedBox(width: 8),
                  Text(
                    'Cortex History',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.questBlue,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    onPressed: onStartNewChat,
                    icon: const Icon(LucideIcons.squarePen, size: 15),
                    label: const Text(
                      'New Chat',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: colors.border.withValues(alpha: 0.5), height: 1),
            if (sessions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 36,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.history,
                      size: 36,
                      color: colors.textMuted,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No archived Cortex chats yet',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap New Chat to save your current conversation here and start fresh.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) => Divider(
                    color: colors.border.withValues(alpha: 0.4),
                    height: 1,
                    indent: 16,
                  ),
                  itemBuilder: (context, i) {
                    final s = sessions[i];
                    return ListTile(
                      onTap: () => onSelectSession(s.sessionId),
                      leading: CircleAvatar(
                        radius: 19,
                        backgroundColor:
                            colors.questBlue.withValues(alpha: 0.14),
                        child: Icon(
                          LucideIcons.messageSquare,
                          size: 17,
                          color: colors.questBlue,
                        ),
                      ),
                      title: Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        '${s.preview} • ${s.timeLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete session',
                        icon: Icon(
                          LucideIcons.trash2,
                          size: 17,
                          color: colors.textMuted,
                        ),
                        onPressed: () => onDeleteSession(s.sessionId),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}
