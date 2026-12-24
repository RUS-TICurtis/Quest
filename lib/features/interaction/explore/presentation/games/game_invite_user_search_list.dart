import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

/// Searchable list of direct-chat users for mini-game invites.
class GameInviteUserSearchList extends StatefulWidget {
  final List<ChatThread> threads;
  final bool isSending;
  final ValueChanged<ChatThread> onSelect;

  const GameInviteUserSearchList({
    super.key,
    required this.threads,
    required this.isSending,
    required this.onSelect,
  });

  @override
  State<GameInviteUserSearchList> createState() =>
      _GameInviteUserSearchListState();
}

class _GameInviteUserSearchListState extends State<GameInviteUserSearchList> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final query = _searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.threads
        : widget.threads
            .where((t) => t.name.toLowerCase().contains(query))
            .toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            textCapitalization: TextCapitalization.sentences,
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: colors.textPrimary, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Search friends',
              hintStyle: TextStyle(color: colors.textMuted),
              prefixIcon: Icon(
                LucideIcons.search,
                size: 18,
                color: colors.textMuted,
              ),
              filled: true,
              fillColor: colors.background,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'No matching friends.',
              style: TextStyle(color: colors.textMuted, fontSize: 13.5),
            ),
          )
        else
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              itemCount: filtered.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                thickness: 0.5,
                color: colors.border.withValues(alpha: 0.45),
              ),
              itemBuilder: (_, index) {
                final thread = filtered[index];
                return ListTile(
                  leading: AppAvatar(
                    name: thread.name,
                    avatarUrl: thread.avatarUrl,
                    radius: 20,
                  ),
                  title: Text(
                    thread.name,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 14.5,
                    ),
                  ),
                  trailing: widget.isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          LucideIcons.send,
                          size: 18,
                          color: colors.questBlue,
                        ),
                  onTap: widget.isSending ? null : () => widget.onSelect(thread),
                );
              },
            ),
          ),
      ],
    );
  }
}
