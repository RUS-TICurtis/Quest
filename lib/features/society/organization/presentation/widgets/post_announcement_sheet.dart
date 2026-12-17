import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/widgets/quest_button.dart';
import 'package:quest/features/society/communities/data/communities_provider.dart';
import 'package:quest/features/interaction/stories/data/stories_provider.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

class PostAnnouncementSheet extends ConsumerStatefulWidget {
  const PostAnnouncementSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => PostAnnouncementSheet(),
    );
  }

  @override
  ConsumerState<PostAnnouncementSheet> createState() =>
      _PostAnnouncementSheetState();
}

class _PostAnnouncementSheetState extends ConsumerState<PostAnnouncementSheet> {
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();
  String? _selectedCommunityId;
  bool _sendPushNotification = true;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final title = _titleController.text.trim();
    final message = _messageController.text.trim();

    if (title.isEmpty || message.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.colors.crimson,
          content: Text('Please provide an announcement headline and body.'),
        ),
      );
      return;
    }

    final communitiesState = ref.read(communitiesProvider).value;
    if (communitiesState == null) return;

    setState(() => _isSubmitting = true);
    final colors = context.colors;

    try {
      final targetComm = communitiesState.communities.firstWhere(
        (c) => c.id == (_selectedCommunityId ?? '1'),
        orElse: () => communitiesState.communities.first,
      );

      // Add to stories
      final newStory = StoryItem(
        id: '${DateTime.now().millisecondsSinceEpoch}',
        authorName: targetComm.name,
        authorAvatar:
            'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=200',
        createdAt: DateTime.now(),
        title: title,
        content: message,
        gradient: [colors.crimson, colors.auroraPurple],
      );
      ref.read(storiesProvider.notifier).addStory(newStory);

      // Send broadcast message to community chat
      ref
          .read(chatProvider.notifier)
          .sendMessage(
            threadId: targetComm.id,
            text: '📢 [ANNOUNCEMENT] $title:\n$message',
          );

      // Add host XP
      ref.read(userProvider.notifier).addXp(50);

      String? pushWarning;
      if (_sendPushNotification) {
        try {
          await Supabase.instance.client.functions.invoke(
            'dispatch-push-notification',
            body: {
              'type': 'MESSAGE_ANNOUNCEMENT',
              'title': title,
              'body': message,
              'announcementId': newStory.id,
              'communityId': targetComm.id,
              'communityName': targetComm.name,
              'route': '/notifications',
            },
          );
        } on FunctionException catch (e) {
          pushWarning = (e.status == 401 || e.status == 403)
              ? 'Posted locally (admin role required for global push).'
              : 'Posted locally (push dispatch failed: ${e.status}).';
        } catch (_) {
          pushWarning = 'Posted locally (push dispatch unavailable offline).';
        }
      }

      if (!mounted) return;
      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: pushWarning != null ? colors.amber : colors.emerald,
          content: Text(
            pushWarning ??
                'Announcement broadcasted to ${targetComm.name}! (+50 Host XP)',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final communitiesStateAsync = ref.watch(communitiesProvider);
    final communitiesState = communitiesStateAsync.value;

    if (communitiesState == null) {
      return SizedBox(
        height: 200,
        child: Center(
          child: CircularProgressIndicator(color: context.colors.questBlue),
        ),
      );
    }

    if (_selectedCommunityId == null &&
        communitiesState.communities.isNotEmpty) {
      _selectedCommunityId = communitiesState.communities.first.id;
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            SizedBox(height: 16),

            Row(
              children: [
                Icon(LucideIcons.megaphone, color: context.colors.crimson, size: 26),
                SizedBox(width: 10),
                Text(
                  'Broadcast Announcement',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: _selectedCommunityId,
              dropdownColor: context.colors.card,
              style: TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Target Community',
                filled: true,
                fillColor: context.colors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              items: communitiesState.communities
                  .map(
                    (c) => DropdownMenuItem(
                      value: c.id,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _selectedCommunityId = v),
            ),
            SizedBox(height: 12),

            TextField(
              textCapitalization: TextCapitalization.sentences,
              controller: _titleController,
              style: TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Announcement Title / Subject',
                labelStyle: TextStyle(color: context.colors.textMuted),
                filled: true,
                fillColor: context.colors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            SizedBox(height: 12),

            TextField(
              textCapitalization: TextCapitalization.sentences,
              controller: _messageController,
              maxLines: 4,
              style: TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Announcement Body & Details',
                labelStyle: TextStyle(color: context.colors.textMuted),
                filled: true,
                fillColor: context.colors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            SizedBox(height: 16),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _sendPushNotification,
              title: Text(
                'Send Instant Push Notification',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'Alert all community members immediately',
                style: TextStyle(color: context.colors.textMuted, fontSize: 12),
              ),
              activeThumbColor: context.colors.crimson,
              onChanged: (val) => setState(() => _sendPushNotification = val),
            ),
            SizedBox(height: 20),

            QuestButton(
              label: 'Send Broadcast (+50 Host XP)',
              variant: QuestButtonVariant.primary,
              isFullWidth: true,
              icon: LucideIcons.send,
              onPressed: _isSubmitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
