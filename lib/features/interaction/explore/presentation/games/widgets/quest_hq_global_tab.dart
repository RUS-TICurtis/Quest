import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_share_sheet.dart';

/// Curated featured/community quests tab with 1-tap Assign and Share actions.
class QuestHqGlobalTab extends StatelessWidget {
  final List<({String text, String category, int xp})> quests;
  final ValueChanged<String> onAssign;

  const QuestHqGlobalTab({
    super.key,
    required this.quests,
    required this.onAssign,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (quests.isEmpty) {
      return Center(
        child: Text(
          'No matching quests.',
          style: TextStyle(color: colors.textMuted, fontSize: 14),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: quests.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        indent: 16,
        thickness: 0.5,
        color: colors.border.withValues(alpha: 0.45),
      ),
      itemBuilder: (context, index) {
        final q = quests[index];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.questBlue.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  LucideIcons.globe,
                  size: 18,
                  color: colors.questBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          q.category,
                          style: TextStyle(
                            color: colors.questBlue,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '+${q.xp} XP',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      q.text,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.questBlue,
                            side: BorderSide(
                              color: colors.questBlue.withValues(alpha: 0.4),
                            ),
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            onAssign(q.text);
                          },
                          child: const Text(
                            'Assign',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Share',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            LucideIcons.share2,
                            size: 17,
                            color: colors.textMuted,
                          ),
                          onPressed: () => QuestHqShareSheet.show(
                            context: context,
                            questText: q.text,
                            category: q.category,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
