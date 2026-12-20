import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _AnonymousNote {
  final String id;
  final String text;
  final DateTime sentAt;

  const _AnonymousNote({
    required this.id,
    required this.text,
    required this.sentAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'sentAt': sentAt.toIso8601String(),
      };

  factory _AnonymousNote.fromJson(Map<String, dynamic> json) => _AnonymousNote(
        id: json['id']?.toString() ?? '',
        text: json['text']?.toString() ?? '',
        sentAt: DateTime.tryParse(json['sentAt']?.toString() ?? '') ??
            DateTime.now(),
      );
}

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
  String? _selectedRecipientUserId;
  bool _showInbox = false;
  bool _inboxActive = true;
  bool _isSending = false;
  final List<_AnonymousNote> _inboxNotes = [];
  RealtimeChannel? _inboxChannel;

  String get _currentUid =>
      Supabase.instance.client.auth.currentUser?.id ?? 'guest';

  String get _notesStorageKey => 'quest_anon_inbox_notes_$_currentUid';

  @override
  void initState() {
    super.initState();
    try {
      _inboxActive =
          ref.read(localStorageServiceProvider).getBool(_inboxEnabledKey);
    } catch (_) {}
    _loadSavedNotes();
    _subscribeRealtimeInbox();
  }

  Future<void> _loadSavedNotes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_notesStorageKey) ?? const [];
      final loaded = raw
          .map((s) {
            try {
              return _AnonymousNote.fromJson(
                jsonDecode(s) as Map<String, dynamic>,
              );
            } catch (_) {
              return null;
            }
          })
          .whereType<_AnonymousNote>()
          .toList();
      if (mounted) {
        setState(() {
          _inboxNotes
            ..clear()
            ..addAll(loaded);
        });
      }
    } catch (_) {}
  }

  Future<void> _persistNotes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _notesStorageKey,
        _inboxNotes.map((n) => jsonEncode(n.toJson())).toList(),
      );
    } catch (_) {}
  }

  void _subscribeRealtimeInbox() {
    final uid = _currentUid;
    if (uid == 'guest') return;

    final ch = Supabase.instance.client.channel('quest_anon_inbox_$uid');
    ch
        .onBroadcast(
          event: 'anon_note',
          callback: (payload) {
            if (!_inboxActive || !mounted) return;
            final note = _AnonymousNote.fromJson(payload);
            if (note.text.trim().isEmpty) return;
            if (_inboxNotes.any((n) => n.id == note.id)) return;
            HapticFeedback.lightImpact();
            setState(() {
              _inboxNotes.insert(0, note);
            });
            _persistNotes();
          },
        )
        .subscribe();
    _inboxChannel = ch;
  }

  @override
  void dispose() {
    if (_inboxChannel != null) {
      Supabase.instance.client.removeChannel(_inboxChannel!);
    }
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
    final targetUserId = _selectedRecipientUserId;
    if (targetUserId == null || text.isEmpty || _isSending) return;

    HapticFeedback.mediumImpact();
    setState(() => _isSending = true);

    try {
      // Deliver strictly via anonymous Realtime Broadcast channel (zero sender
      // identity, never inserted into DMs or chat_messages).
      final note = _AnonymousNote(
        id: 'anon_${DateTime.now().microsecondsSinceEpoch}',
        text: text,
        sentAt: DateTime.now().toUtc(),
      );
      final targetChannel =
          Supabase.instance.client.channel('quest_anon_inbox_$targetUserId');
      targetChannel.subscribe();
      await targetChannel.sendBroadcastMessage(
        event: 'anon_note',
        payload: note.toJson(),
      );
      await Supabase.instance.client.removeChannel(targetChannel);

      _msgController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Anonymous note delivered — your identity is hidden!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('[AnonymousMessageScreen] Send error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not deliver anonymous note. Please try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final allThreads = ref.watch(chatProvider).value?.threads ?? [];
    final recipientThreads = allThreads
        .where(
          (t) =>
              !t.isAiCoach &&
              !t.isChannel &&
              !t.isGroup &&
              t.otherUserId != null &&
              t.otherUserId!.isNotEmpty,
        )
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
                              ? 'Live real-time inbox — senders stay 100% hidden'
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
                  label: Text('My Inbox (${_inboxNotes.length})'),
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
                child: _inboxNotes.isEmpty
                    ? Center(
                        child: Text(
                          'No anonymous messages yet.',
                          style: TextStyle(color: colors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _inboxNotes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final note = _inboxNotes[i];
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
                                Row(
                                  children: [
                                    Icon(
                                      LucideIcons.venetianMask,
                                      size: 13,
                                      color: colors.questBlue,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Anonymous Sender',
                                      style: TextStyle(
                                        color: colors.questBlue,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  note.text,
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
                    final targetUid = t.otherUserId!;
                    final isSelected = _selectedRecipientUserId == targetUid;
                    return ChoiceChip(
                      label: Text(t.name),
                      selected: isSelected,
                      selectedColor: colors.questBlue,
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) =>
                          setState(() => _selectedRecipientUserId = targetUid),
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
                  onPressed: !_isSending &&
                          _selectedRecipientUserId != null &&
                          _msgController.text.trim().isNotEmpty
                      ? _sendAnonymous
                      : null,
                  icon: const Icon(LucideIcons.send, size: 18),
                  label: Text(
                    _isSending ? 'Sending...' : 'Send Anonymously',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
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
