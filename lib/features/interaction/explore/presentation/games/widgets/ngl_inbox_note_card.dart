import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/data/anonymous_inbox_note.dart';

/// Edge-to-edge tonal row for a received anonymous note using Quest app colors.
class NglInboxNoteCard extends StatelessWidget {
  final AnonymousInboxNote note;
  final String relativeTime;
  final VoidCallback onTap;

  const NglInboxNoteCard({
    super.key,
    required this.note,
    required this.relativeTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isUnread = !note.isRead;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isUnread
              ? colors.questBlue.withValues(alpha: 0.12)
              : colors.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (isUnread) ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: colors.questBlue,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ] else ...[
                  Icon(
                    LucideIcons.venetianMask,
                    size: 13,
                    color: colors.textMuted,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  isUnread ? 'New note' : 'Anonymous',
                  style: TextStyle(
                    color: isUnread ? colors.questBlue : colors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '· $relativeTime',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 11.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                if (note.replyText != null)
                  Text(
                    'Replied',
                    style: TextStyle(
                      color: colors.questBlue,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Text(
                    'Reply',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              note.text,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 15,
                fontWeight: isUnread ? FontWeight.w600 : FontWeight.w400,
                height: 1.38,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
