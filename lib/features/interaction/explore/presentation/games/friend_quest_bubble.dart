import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_hq_link_parser.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FriendQuestBubble extends ConsumerStatefulWidget {
  final String threadId;
  final String questText;
  final bool isMe;
  final String? time;
  final VoidCallback? onTap;

  const FriendQuestBubble({
    super.key,
    required this.threadId,
    required this.questText,
    required this.isMe,
    this.time,
    this.onTap,
  });

  @override
  ConsumerState<FriendQuestBubble> createState() => _FriendQuestBubbleState();
}

class _FriendQuestBubbleState extends ConsumerState<FriendQuestBubble> {
  String _status = 'pending'; // pending | accepted | completed | declined
  bool _isSubmitting = false;

  String get _legacyKey => stableQuestKey(widget.threadId, widget.questText);
  String get _statusKey => '${_legacyKey}_status';

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final saved = prefs.getString(_statusKey);
    if (saved != null && saved.isNotEmpty) {
      setState(() => _status = saved);
    } else if (prefs.getBool(_legacyKey) ?? false) {
      setState(() => _status = 'completed');
    }
  }

  Future<void> _saveStatus(String next) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_statusKey, next);
    if (next == 'completed') {
      await prefs.setBool(_legacyKey, true);
    }
  }

  String get _cleanTitle =>
      widget.questText.replaceFirst('🎯 Friend quest:', '').trim();

  Future<void> _acceptQuest() async {
    if (_isSubmitting) return;
    HapticFeedback.selectionClick();
    await _saveStatus('accepted');
    if (mounted) setState(() => _status = 'accepted');
  }

  Future<void> _declineQuest() async {
    if (_isSubmitting) return;
    HapticFeedback.selectionClick();
    await _saveStatus('declined');
    if (mounted) setState(() => _status = 'declined');
  }

  Future<void> _submitProof() async {
    final colors = context.colors;
    final proofController = TextEditingController();
    final proof = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.border),
        ),
        title: Text(
          'Submit proof',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: TextField(
            textCapitalization: TextCapitalization.sentences,
            controller: proofController,
            autofocus: true,
            maxLines: 3,
            style: TextStyle(color: colors.textPrimary, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Add a note or link as proof',
              hintStyle: TextStyle(color: colors.textMuted),
              filled: true,
              fillColor: colors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.questBlue),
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
      await _saveStatus('completed');
      if (mounted) {
        setState(() => _status = 'completed');
      }
    } catch (error) {
      debugPrint('[FriendQuestBubble] Submit proof error: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't submit proof. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isCompleted = _status == 'completed';
    final isDeclined = _status == 'declined';
    final accent = isCompleted
        ? colors.emerald
        : isDeclined
            ? colors.textMuted
            : colors.questBlue;

    return GestureDetector(
      onTap: widget.onTap,
      child: Align(
        alignment: widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.all(14),
          constraints: const BoxConstraints(maxWidth: 300),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accent.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    isCompleted ? LucideIcons.check : LucideIcons.target,
                    size: 16,
                    color: accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Quest',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  if (widget.time != null && widget.time!.isNotEmpty)
                    Text(
                      widget.time!,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 11,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _cleanTitle,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              if (widget.isMe)
                Row(
                  children: [
                    Text(
                      'Sent',
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                    const Spacer(),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        context.push('/explore/quests-hq');
                      },
                      child: Text(
                        'Quest HQ',
                        style: TextStyle(
                          color: colors.questBlue,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                )
              else if (_status == 'pending')
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _isSubmitting ? null : _declineQuest,
                        child: const Text('Decline'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.questBlue,
                          minimumSize: const Size(0, 40),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _isSubmitting ? null : _acceptQuest,
                        child: const Text('Accept'),
                      ),
                    ),
                  ],
                )
              else if (_status == 'accepted')
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.emerald,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _isSubmitting ? null : _submitProof,
                    icon: _isSubmitting
                        ? const SizedBox.square(
                            dimension: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.check, size: 16),
                    label: Text(_isSubmitting ? 'Sending...' : 'Complete'),
                  ),
                )
              else
                Text(
                  isCompleted ? 'Completed' : 'Declined',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
