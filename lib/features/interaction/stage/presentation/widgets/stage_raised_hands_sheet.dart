import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/stage/data/stage_models.dart';

/// Host/Moderator Raised-Hand Queue sheet with 1-tap `Invite` and `Dismiss`.
class StageRaisedHandsSheet extends StatelessWidget {
  final List<StageParticipant> raisedHands;
  final ValueChanged<String> onInvite;
  final ValueChanged<String> onDismiss;

  const StageRaisedHandsSheet({
    super.key,
    required this.raisedHands,
    required this.onInvite,
    required this.onDismiss,
  });

  static const IconData _handIcon = LucideIcons.hand;
  static const IconData _micIcon = LucideIcons.mic;
  static const IconData _xIcon = LucideIcons.x;

  static Future<void> show(
    BuildContext context, {
    required List<StageParticipant> raisedHands,
    required ValueChanged<String> onInvite,
    required ValueChanged<String> onDismiss,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StageRaisedHandsSheet(
        raisedHands: raisedHands,
        onInvite: onInvite,
        onDismiss: onDismiss,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.6,
        ),
        child: Material(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          clipBehavior: Clip.antiAlias,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.textPrimary.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  const Icon(_handIcon, size: 18, color: AppColors.amber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Raised Hands',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${raisedHands.length}',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 0.5, thickness: 0.5),
            if (raisedHands.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
                child: Text(
                  'No hands raised right now.',
                  style: TextStyle(color: colors.textMuted, fontSize: 14),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: raisedHands.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 0.5, thickness: 0.5, indent: 68),
                  itemBuilder: (ctx, index) {
                    final person = raisedHands[index];
                    final hasAvatar = person.avatar.trim().isNotEmpty;
                    final initial = person.name.trim().isNotEmpty
                        ? person.name.trim()[0].toUpperCase()
                        : 'Q';
                    return ListTile(
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundImage:
                            hasAvatar ? NetworkImage(person.avatar) : null,
                        child: !hasAvatar ? Text(initial) : null,
                      ),
                      title: Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              onDismiss(person.id);
                              Navigator.of(ctx).pop();
                            },
                            tooltip: 'Dismiss',
                            icon: Icon(
                              _xIcon,
                              size: 18,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 4),
                          FilledButton.tonalIcon(
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              onInvite(person.id);
                              Navigator.of(ctx).pop();
                            },
                            icon: const Icon(_micIcon, size: 14),
                            label: const Text('Invite'),
                          ),
                        ],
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
