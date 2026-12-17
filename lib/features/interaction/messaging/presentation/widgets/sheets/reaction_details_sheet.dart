import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Displays who reacted to a message, grouped by emoji.
class ReactionDetailsSheet extends StatefulWidget {
  final List<BubbleReaction> reactions;

  const ReactionDetailsSheet({super.key, required this.reactions});

  static Future<void> show(
    BuildContext context, {
    required List<BubbleReaction> reactions,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ReactionDetailsSheet(reactions: reactions),
    );
  }

  @override
  State<ReactionDetailsSheet> createState() => _ReactionDetailsSheetState();
}

class _ReactionDetailsSheetState extends State<ReactionDetailsSheet> {
  Map<String, Map<String, dynamic>> _profiles = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    final ids = widget.reactions
        .expand((r) => r.userIds)
        .where((id) => id.isNotEmpty && id != 'me')
        .toSet()
        .toList();

    if (ids.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final rows = await Supabase.instance.client
          .from('profiles')
          .select('id, name, username, avatar_url')
          .inFilter('id', ids);

      final map = <String, Map<String, dynamic>>{};
      for (final row in (rows as List).cast<Map<String, dynamic>>()) {
        final id = row['id']?.toString();
        if (id != null) map[id] = row;
      }
      if (mounted) {
        setState(() {
          _profiles = map;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final entries = <(String emoji, String userId)>[];
    for (final r in widget.reactions) {
      for (final uid in r.userIds) {
        entries.add((r.emoji, uid));
      }
    }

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
              'Reactions',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: CircularProgressIndicator(color: colors.questBlue),
                ),
              )
            else if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No reactions yet.',
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  itemBuilder: (_, idx) {
                    final (emoji, uid) = entries[idx];
                    final prof = _profiles[uid];
                    final name = (prof?['name'] as String?)?.trim();
                    final username = (prof?['username'] as String?)?.trim();
                    final displayName = (name != null && name.isNotEmpty)
                        ? name
                        : ((username != null && username.isNotEmpty)
                            ? '@$username'
                            : (uid == 'me' ? 'You' : 'Explorer'));

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: AppAvatar(
                        avatarUrl: prof?['avatar_url'] as String?,
                        name: displayName,
                        radius: 18,
                      ),
                      title: Text(
                        displayName,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: Text(
                        emoji,
                        style: const TextStyle(fontSize: 20),
                      ),
                      onTap: uid == 'me'
                          ? null
                          : () {
                              Navigator.of(context).pop();
                              context.push('/profile/$uid');
                            },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
