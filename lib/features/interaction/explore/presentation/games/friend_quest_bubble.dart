import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FriendQuestBubble extends ConsumerStatefulWidget {
  final String threadId;
  final String questText;
  final bool isMe;

  const FriendQuestBubble({
    super.key,
    required this.threadId,
    required this.questText,
    required this.isMe,
  });

  @override
  ConsumerState<FriendQuestBubble> createState() => _FriendQuestBubbleState();
}

class _FriendQuestBubbleState extends ConsumerState<FriendQuestBubble> {
  bool _accepted = false;
  bool _isSubmitting = false;

  String get _storageKey =>
      'friend_quest_done_${widget.threadId}_${widget.questText.hashCode}';

  @override
  void initState() {
    super.initState();
    _loadCompletionState();
  }

  Future<void> _loadCompletionState() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted && (prefs.getBool(_storageKey) ?? false)) {
      setState(() => _accepted = true);
    }
  }

  String get _cleanTitle =>
      widget.questText.replaceFirst('🎯 Friend quest:', '').trim();

  Future<void> _acceptAndSubmitProof() async {
    final proofController = TextEditingController();
    final proof = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Submit proof'),
        content: TextField(
          textCapitalization: TextCapitalization.sentences,
          controller: proofController,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Add a note or link as proof',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, proofController.text.trim()),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
    proofController.dispose();

    if (proof == null || !mounted || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    HapticFeedback.mediumImpact();
    try {
      final summary = proof.isEmpty
          ? '✅ Quest completed: $_cleanTitle'
          : '✅ Quest completed: $_cleanTitle\nProof: $proof';
      await ref
          .read(chatProvider.notifier)
          .sendMessage(threadId: widget.threadId, text: summary);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_storageKey, true);
      if (mounted) {
        setState(() => _accepted = true);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.questBlue.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.target, size: 15, color: colors.questBlue),
                const SizedBox(width: 6),
                Text(
                  'Quest',
                  style: TextStyle(
                    color: colors.questBlue,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _cleanTitle,
              style: TextStyle(color: colors.textPrimary, fontSize: 14),
            ),
            if (!widget.isMe) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _accepted ? colors.textMuted : colors.questBlue,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: (_accepted || _isSubmitting)
                      ? null
                      : _acceptAndSubmitProof,
                  child: Text(_accepted ? 'Completed' : 'Accept'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
