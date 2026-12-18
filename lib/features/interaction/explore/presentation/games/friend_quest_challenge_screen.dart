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
  ];

  final TextEditingController _customController = TextEditingController();
  String _selectedPrompt = _prompts.first;
  String? _selectedThreadId;

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  Future<void> _sendChallenge() async {
    final text = _customController.text.trim().isNotEmpty
        ? _customController.text.trim()
        : _selectedPrompt;
    final threadId = _selectedThreadId;
    if (threadId == null || text.isEmpty) return;

    HapticFeedback.mediumImpact();
    await ref.read(chatProvider.notifier).sendMessage(
          threadId: threadId,
          text: '🎯 **Friend Quest Challenge:** $text',
        );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quest challenge sent!')),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final threads = (ref.watch(chatProvider).value?.threads ?? [])
        .where((t) => !t.isAiCoach && !t.isChannel)
        .toList();

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Friend Quests',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Pick a confidence-building "Do This" quest or write your own:',
            style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          ..._prompts.map((p) {
            final selected = _selectedPrompt == p && _customController.text.isEmpty;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _customController.clear();
                  setState(() => _selectedPrompt = p);
                },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.questBlue.withValues(alpha: 0.14)
                        : colors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? colors.questBlue : colors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.target,
                        size: 18,
                        color: selected ? colors.questBlue : colors.textMuted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          p,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13.5,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          TextField(
            controller: _customController,
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Or write a custom "Do This" quest...',
              hintStyle: TextStyle(color: colors.textMuted),
              filled: true,
              fillColor: colors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.border),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Send to Friend',
            style: TextStyle(
              color: colors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          if (threads.isEmpty)
            Text(
              'Start a chat first to challenge a friend.',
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
              onPressed: _selectedThreadId != null ? _sendChallenge : null,
              icon: const Icon(LucideIcons.send, size: 18),
              label: const Text(
                'Send Quest Challenge',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
