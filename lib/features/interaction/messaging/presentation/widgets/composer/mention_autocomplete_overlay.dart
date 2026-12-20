import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/data/models/room_participant.dart';

/// Flat tonal `@mention` autocomplete list displayed directly above the
/// composer when typing `@` inside a group chat.
class MentionAutocompleteOverlay extends StatelessWidget {
  final List<RoomParticipant> participants;
  final String query;
  final ValueChanged<RoomParticipant> onSelect;

  const MentionAutocompleteOverlay({
    super.key,
    required this.participants,
    required this.query,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cleanQuery = query.trim().toLowerCase();
    final matches = participants.where((p) {
      if (cleanQuery.isEmpty) return true;
      final name = p.name.toLowerCase();
      final username = (p.username ?? '').toLowerCase();
      return name.contains(cleanQuery) || username.contains(cleanQuery);
    }).take(6).toList();

    if (matches.isEmpty) return const SizedBox.shrink();

    return Container(
      constraints: const BoxConstraints(maxHeight: 210),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(color: colors.border.withValues(alpha: 0.45), width: 0.5),
          bottom: BorderSide(color: colors.border.withValues(alpha: 0.45), width: 0.5),
        ),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: matches.length,
        separatorBuilder: (_, _) => const FlatHairlineDivider(indent: 56),
        itemBuilder: (context, index) {
          final member = matches[index];
          final username = member.username?.trim();
          return ListTile(
            dense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            leading: AppAvatar(
              name: member.name,
              avatarUrl: member.avatarUrl,
              radius: 16,
              fontSize: 12,
            ),
            title: Text(
              member.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: (username != null && username.isNotEmpty)
                ? Text(
                    '@$username',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.questBlue, fontSize: 12),
                  )
                : null,
            onTap: () {
              HapticFeedback.selectionClick();
              onSelect(member);
            },
          );
        },
      ),
    );
  }
}
