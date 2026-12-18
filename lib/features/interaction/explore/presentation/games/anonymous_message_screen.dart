import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';

class AnonymousMessageScreen extends ConsumerStatefulWidget {
  const AnonymousMessageScreen({super.key});

  @override
  ConsumerState<AnonymousMessageScreen> createState() =>
      _AnonymousMessageScreenState();
}

class _AnonymousMessageScreenState
    extends ConsumerState<AnonymousMessageScreen> {
  static const _inboxEnabledKey = 'quest_anonymous_inbox_enabled';

  final TextEditingController _msgController = TextEditingController();
  String? _selectedThreadId;
  bool _showInbox = false;
  bool _inboxActive = true;

  @override
  void initState() {
    super.initState();
    try {
      _inboxActive =
          ref.read(localStorageServiceProvider).getBool(_inboxEnabledKey);
    } catch (_) {}
  }

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  Future<void> _toggleInbox(bool value) async {
    HapticFeedback.selectionClick();
    setState(() => _inboxActive = value);
    try {
      await ref
          .read(localStorageServiceProvider)
          .setBool(_inboxEnabledKey, value);
    } catch (_) {}
  }

  Future<void> _sendAnonymous() async {
    final text = _msgController.text.trim();
    final threadId = _selectedThreadId;
    if (threadId == null || text.isEmpty) return;

    HapticFeedback.mediumImpact();
    await ref.read(chatProvider.notifier).sendMessage(
          threadId: threadId,
          text: '🕶️ **Anonymous Note:** $text',
        );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anonymous message sent!')),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final allThreads = ref.watch(chatProvider).value?.threads ?? [];
    final recipientThreads =
        allThreads.where((t) => !t.isAiCoach && !t.isChannel).toList();

    // Routed anonymous inbox: collects incoming anonymous notes across chats
    // without displaying sender identity.
    final inboxMessages = allThreads
        .expand((t) => t.messages)
        .where((m) => !m.isMe && m.text.startsWith('🕶️'))
        .toList();

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Anonymous Inbox',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Activate / Deactivate Anonymous Inbox Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _inboxActive
                      ? colors.questBlue.withValues(alpha: 0.5)
                      : colors.border,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.venetianMask,
                    color: _inboxActive ? colors.questBlue : colors.textMuted,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _inboxActive
                              ? 'Anonymous Inbox Active'
                              : 'Anonymous Inbox Paused',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          _inboxActive
                              ? 'Friends can send you masked confessions & quests'
                              : 'Deactivated — no new anonymous messages',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _inboxActive,
                    activeThumbColor: colors.questBlue,
                    onChanged: _toggleInbox,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Mode Toggle: Send vs My Inbox
            Row(
              children: [
                ChoiceChip(
                  label: const Text('Send Note'),
                  selected: !_showInbox,
                  selectedColor: colors.questBlue,
                  labelStyle: TextStyle(
                    color: !_showInbox ? Colors.white : colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => setState(() => _showInbox = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('My Inbox (${inboxMessages.length})'),
                  selected: _showInbox,
                  selectedColor: colors.questBlue,
                  labelStyle: TextStyle(
                    color: _showInbox ? Colors.white : colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => setState(() => _showInbox = true),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (_showInbox)
              Expanded(
                child: inboxMessages.isEmpty
                    ? Center(
                        child: Text(
                          'No anonymous messages yet.',
                          style: TextStyle(color: colors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: inboxMessages.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final msg = inboxMessages[i];
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: colors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Anonymous Sender',
                                  style: TextStyle(
                                    color: colors.questBlue,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  msg.text
                                      .replaceFirst('🕶️ **Anonymous Note:** ', ''),
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.border),
                ),
                child: TextField(
                  controller: _msgController,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(color: colors.textPrimary),
                  decoration: InputDecoration(
                    hintText:
                        'Write a confession, encouragement, or secret quest...',
                    hintStyle: TextStyle(color: colors.textMuted),
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Recipient',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              if (recipientThreads.isEmpty)
                Text(
                  'Start a chat first to send an anonymous note.',
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: recipientThreads.take(10).map((t) {
                    final isSelected = _selectedThreadId == t.id;
                    return ChoiceChip(
                      label: Text(t.name),
                      selected: isSelected,
                      selectedColor: colors.questBlue,
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) =>
                          setState(() => _selectedThreadId = t.id),
                    );
                  }).toList(),
                ),
              const Spacer(),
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
                  onPressed: _selectedThreadId != null &&
                          _msgController.text.trim().isNotEmpty
                      ? _sendAnonymous
                      : null,
                  icon: const Icon(LucideIcons.send, size: 18),
                  label: const Text(
                    'Send Anonymously',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
