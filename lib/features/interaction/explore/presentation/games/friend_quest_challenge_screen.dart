import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class FriendQuestChallengeScreen extends ConsumerStatefulWidget {
  const FriendQuestChallengeScreen({super.key});

  @override
  ConsumerState<FriendQuestChallengeScreen> createState() =>
      _FriendQuestChallengeScreenState();
}

class _FriendQuestChallengeScreenState
    extends ConsumerState<FriendQuestChallengeScreen> {
  static const _prompts = [
    'Compliment a stranger or coworker genuinely today.',
    'Send a 10-second voice note sharing one win from this week.',
    'Ask someone a question you have been holding back.',
    'Step outside for a 5-minute walk with no phone.',
    'Message a friend you have not spoken to in a month.',
    'Invite a friend to grab coffee or lunch in person this week.',
    'Do a 25-minute deep-focus sprint with zero notifications.',
    'Share a song that puts you in a great mood in a group chat.',
    'Drink a full glass of water and stretch for 3 minutes.',
    'Write down 3 things you are grateful for today.',
    'Introduce two friends who should know each other.',
    'Join a live Quest Stage and ask one question.',
    'Take a sunset or sky photo and post it to Stories.',
    'Clean up your desk or workspace in 5 minutes flat.',
    'Celebrate someone else’s win publicly today.',
    'Try a new study spot, cafe, or park near campus.',
  ];

  final TextEditingController _customController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  String _selectedPrompt = _prompts.first;
  String? _selectedThreadId;
  String _selectedFilter = 'All';
  bool _isSending = false;

  static const _filters = ['All', 'Social', 'Focus', 'Wellness'];

  @override
  void dispose() {
    _customController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _sendChallenge() async {
    final text = _customController.text.trim().isNotEmpty
        ? _customController.text.trim()
        : _selectedPrompt;
    final threadId = _selectedThreadId;
    if (threadId == null || text.isEmpty || _isSending) return;

    HapticFeedback.mediumImpact();
    setState(() => _isSending = true);
    try {
      await ref
          .read(chatProvider.notifier)
          .sendMessage(threadId: threadId, text: '🎯 Friend quest: $text');

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Quest sent.')));
        Navigator.of(context).pop();
      }
    } catch (error) {
      debugPrint('[FriendQuestChallengeScreen] Send error: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't send. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final threads = (ref.watch(chatProvider).value?.threads ?? [])
        .where((thread) => !thread.isAiCoach && !thread.isChannel)
        .toList();

    final query = _searchController.text.trim().toLowerCase();
    final filteredPrompts = _prompts.where((p) {
      if (query.isNotEmpty && !p.toLowerCase().contains(query)) return false;
      if (_selectedFilter == 'Social') {
        return p.contains('stranger') || p.contains('friend') || p.contains('question');
      }
      if (_selectedFilter == 'Focus') {
        return p.contains('voice') || p.contains('win');
      }
      if (_selectedFilter == 'Wellness') {
        return p.contains('walk');
      }
      return true;
    }).toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          backgroundColor: colors.background,
          elevation: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quests hub',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              Text(
                'Quest board',
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          bottom: TabBar(
            labelColor: colors.questBlue,
            unselectedLabelColor: colors.textSecondary,
            indicatorColor: colors.questBlue,
            tabs: const [
              Tab(text: 'Assign'),
              Tab(text: 'Inbox'),
              Tab(text: 'Global'),
            ],
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search quests',
                  hintStyle: TextStyle(color: colors.textMuted),
                  prefixIcon: Icon(LucideIcons.search, size: 18, color: colors.textMuted),
                  filled: true,
                  fillColor: colors.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _filters.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) {
                  final filter = _filters[index];
                  final selected = _selectedFilter == filter;
                  return ChoiceChip(
                    label: Text(filter),
                    selected: selected,
                    selectedColor: colors.questBlue,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : colors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _selectedFilter = filter),
                  );
                },
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        'Choose a quest or write your own.',
                        style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
                      ),
                      const SizedBox(height: 12),
                      if (filteredPrompts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            'No matching quests.',
                            style: TextStyle(color: colors.textMuted, fontSize: 13),
                          ),
                        )
                      else
                        ...filteredPrompts.map((p) {
            final selected =
                _selectedPrompt == p && _customController.text.isEmpty;
            return Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    LucideIcons.target,
                    size: 18,
                    color: selected ? colors.questBlue : colors.textMuted,
                  ),
                  title: Text(
                    p,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: selected
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                  trailing: selected
                      ? Icon(
                          LucideIcons.check,
                          size: 18,
                          color: colors.questBlue,
                        )
                      : null,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _customController.clear();
                    setState(() => _selectedPrompt = p);
                  },
                ),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: colors.border.withValues(alpha: 0.45),
                ),
              ],
            );
          }),
          const SizedBox(height: 12),
          TextField(
            textCapitalization: TextCapitalization.sentences,
            controller: _customController,
            inputFormatters: [LengthLimitingTextInputFormatter(280)],
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Write a quest',
              hintStyle: TextStyle(color: colors.textMuted),
              filled: true,
              fillColor: colors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(
                  color: colors.questBlue.withValues(alpha: 0.7),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'To',
            style: TextStyle(
              color: colors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          if (threads.isEmpty)
            Text(
              'No chats yet.',
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: threads.take(10).map((t) {
                final isSelected = _selectedThreadId == t.id;
                return ChoiceChip(
                  label: Text(t.name),
                  selected: isSelected,
                  selectedColor: colors.questBlue,
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => setState(() => _selectedThreadId = t.id),
                );
              }).toList(),
            ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.questBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _selectedThreadId != null && !_isSending
                  ? _sendChallenge
                  : null,
              icon: const Icon(LucideIcons.send, size: 18),
              label: Text(
                _isSending ? 'Sending…' : 'Send',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
                  Center(
                    child: Text(
                      'No quests in your inbox yet.',
                      style: TextStyle(color: colors.textSecondary, fontSize: 14),
                    ),
                  ),
                  Center(
                    child: Text(
                      'Global quests coming soon.',
                      style: TextStyle(color: colors.textSecondary, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
