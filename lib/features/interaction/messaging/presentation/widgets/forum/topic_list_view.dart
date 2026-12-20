import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/flat_section.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_topic.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/forum/create_topic_sheet.dart';

/// Displays the color-coded topic directory for a `forum` group.
/// Selecting a topic invokes [onSelectTopic] to open its filtered thread view.
class TopicListView extends StatefulWidget {
  final String roomId;
  final bool canManageTopics;
  final ValueChanged<ChatTopic> onSelectTopic;

  const TopicListView({
    super.key,
    required this.roomId,
    required this.onSelectTopic,
    this.canManageTopics = false,
  });

  @override
  State<TopicListView> createState() => _TopicListViewState();
}

class _TopicListViewState extends State<TopicListView> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<ChatTopic> _topics = [];

  @override
  void initState() {
    super.initState();
    _loadTopics();
  }

  Future<void> _loadTopics() async {
    try {
      final res = await _supabase
          .from('chat_topics')
          .select()
          .eq('room_id', widget.roomId)
          .order('is_pinned', ascending: false)
          .order('created_at', ascending: true);
      if (mounted) {
        setState(() {
          _topics = (res as List)
              .map((e) => ChatTopic.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[TopicListView] load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openCreateTopicSheet() {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CreateTopicSheet(
        roomId: widget.roomId,
        onCreated: _loadTopics,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: colors.questBlue));
    }

    return Stack(
      children: [
        _topics.isEmpty
            ? Center(
                child: Text(
                  'No topics yet',
                  style: TextStyle(color: colors.textMuted, fontSize: 14),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.only(bottom: 88),
                itemCount: _topics.length,
                separatorBuilder: (_, _) =>
                    const FlatHairlineDivider(indent: 72),
                itemBuilder: (context, index) {
                  final topic = _topics[index];
                  final badgeColor = Color(topic.iconColor | 0xFF000000);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    tileColor: colors.surface,
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          topic.iconEmoji ?? '#',
                          style: TextStyle(
                            color: badgeColor,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            topic.title,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (topic.isPinned)
                          Icon(LucideIcons.pin, size: 14, color: colors.textMuted),
                        if (topic.isClosed)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(LucideIcons.lock,
                                size: 14, color: colors.textMuted),
                          ),
                      ],
                    ),
                    trailing: Icon(
                      LucideIcons.chevronRight,
                      size: 18,
                      color: colors.textMuted,
                    ),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onSelectTopic(topic);
                    },
                  );
                },
              ),
        if (widget.canManageTopics)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              backgroundColor: colors.questBlue,
              onPressed: _openCreateTopicSheet,
              icon: const Icon(LucideIcons.plus, color: Colors.white),
              label: const Text('New Topic', style: TextStyle(color: Colors.white)),
            ),
          ),
      ],
    );
  }
}
