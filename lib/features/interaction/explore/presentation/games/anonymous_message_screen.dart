import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/explore/data/anonymous_inbox_note.dart';
import 'package:quest/features/interaction/explore/data/anonymous_inbox_repository.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_ngl_share_card.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  late final AnonymousInboxRepository _inboxRepository;
  String? _selectedRecipientUserId;
  bool _showInbox = false;
  bool _inboxActive = true;
  bool _isSending = false;
  final List<AnonymousInboxNote> _inboxNotes = [];
  RealtimeChannel? _inboxChannel;

  String get _currentUid =>
      Supabase.instance.client.auth.currentUser?.id ?? 'guest';

  String get _notesStorageKey => 'quest_anon_inbox_notes_$_currentUid';

  @override
  void initState() {
    super.initState();
    _inboxRepository = AnonymousInboxRepository(Supabase.instance.client);
    try {
      _inboxActive = ref
          .read(localStorageServiceProvider)
          .getBool(_inboxEnabledKey);
    } catch (error) {
      debugPrint('[AnonymousMessageScreen] Inbox setting error: $error');
    }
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
              return AnonymousInboxNote.fromLocal(
                jsonDecode(s) as Map<String, dynamic>,
              );
            } catch (error) {
              debugPrint('[AnonymousMessageScreen] Saved note error: $error');
              return null;
            }
          })
          .whereType<AnonymousInboxNote>()
          .toList();
      if (mounted) {
        setState(() => _mergeNotes(loaded));
      }
    } catch (error) {
      debugPrint('[AnonymousMessageScreen] Inbox cache error: $error');
    }
  }

  Future<void> _persistNotes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _notesStorageKey,
        _inboxNotes.map((n) => jsonEncode(n.toLocalJson())).toList(),
      );
    } catch (error) {
      debugPrint('[AnonymousMessageScreen] Save notes error: $error');
    }
  }

  Future<void> _loadServerNotes() async {
    try {
      final notes = await _inboxRepository.fetchNotes(_currentUid);
      if (!mounted) return;
      setState(() => _mergeNotes(notes));
      unawaited(_persistNotes());
    } catch (error) {
      debugPrint('[AnonymousMessageScreen] Load notes error: $error');
      if (mounted) _showMessage("Couldn't load your inbox. Try again.");
    }
  }

  void _mergeNotes(Iterable<AnonymousInboxNote> notes) {
    final byId = {for (final note in _inboxNotes) note.id: note};
    for (final note in notes) {
      if (note.id.isNotEmpty && note.text.trim().isNotEmpty) {
        byId[note.id] = note;
      }
    }
    _inboxNotes
      ..clear()
      ..addAll(byId.values)
      ..sort((a, b) => b.sentAt.compareTo(a.sentAt));
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _subscribeRealtimeInbox() {
    final uid = _currentUid;
    if (uid == 'guest') return;

    _inboxChannel = _inboxRepository.subscribeToInbox(
      recipientId: uid,
      onNote: (note) {
        if (!_inboxActive || !mounted || note.text.trim().isEmpty) return;
        if (_inboxNotes.any((saved) => saved.id == note.id)) return;
        HapticFeedback.lightImpact();
        setState(() => _mergeNotes([note]));
        unawaited(_persistNotes());
      },
      onStatus: (status) {
        if (!mounted) return;
        if (status == RealtimeSubscribeStatus.subscribed) {
          unawaited(_loadServerNotes());
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut) {
          _showMessage("Couldn't connect. Try again.");
        }
      },
    );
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
    if (value) unawaited(_loadServerNotes());
    try {
      await ref
          .read(localStorageServiceProvider)
          .setBool(_inboxEnabledKey, value);
    } catch (error) {
      debugPrint('[AnonymousMessageScreen] Save inbox setting error: $error');
      if (mounted) _showMessage("Couldn't update your inbox setting.");
    }
  }

  Future<void> _sendAnonymous() async {
    final text = _msgController.text.trim();
    final targetUserId = _selectedRecipientUserId;
    if (targetUserId == null || text.isEmpty || _isSending) return;
    if (_currentUid == 'guest') {
      _showMessage('Sign in to send an anonymous note.');
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isSending = true);

    try {
      await _inboxRepository.sendNote(recipientId: targetUserId, text: text);

      _msgController.clear();
      if (mounted) {
        _showMessage('Note sent anonymously.');
      }
    } catch (e) {
      debugPrint('[AnonymousMessageScreen] Send error: $e');
      if (mounted) {
        _showMessage("Couldn't send your note. Try again.");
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quest NGL',
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
            Text(
              'Send messages anonymously',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Copy Quest NGL link',
            icon: const Icon(LucideIcons.link, size: 20),
            onPressed: () async {
              final handle = Supabase
                      .instance.client.auth.currentUser?.userMetadata?['username']
                  ?.toString() ??
                  _currentUid;
              final link = 'https://qwst.run/ngl/$handle';
              await Clipboard.setData(ClipboardData(text: link));
              HapticFeedback.lightImpact();
              if (mounted) {
                _showMessage('Quest NGL link copied');
              }
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                        _inboxActive ? 'Inbox on' : 'Inbox paused',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        _inboxActive
                            ? 'Your name stays hidden when you send.'
                            : 'You won’t receive new notes.',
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
            const SizedBox(height: 12),

            Row(
              children: [
                ChoiceChip(
                  label: const Text('Send'),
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
                  label: Text('Inbox (${_inboxNotes.length})'),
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
                          'No notes yet.',
                          style: TextStyle(color: colors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _inboxNotes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final note = _inboxNotes[i];
                          return GestureDetector(
                            onTap: () {
                              unawaited(_inboxRepository.markRead(note.id));
                              QuestNglShareCardSheet.show(
                                context: context,
                                messageBody: note.text,
                                onReplySaved: (reply) =>
                                    _inboxRepository.replyToNote(
                                  noteId: note.id,
                                  replyText: reply,
                                ),
                              );
                            },
                            child: Container(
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
                                      const Icon(
                                        LucideIcons.venetianMask,
                                        size: 13,
                                        color: Color(0xFFEC4899),
                                      ),
                                      const SizedBox(width: 5),
                                      const Text(
                                        'Quest NGL',
                                        style: TextStyle(
                                          color: Color(0xFFEC4899),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        'Reply & Share',
                                        style: TextStyle(
                                          color: colors.textMuted,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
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
                            ),
                          );
                        },
                      ),
              )
            else ...[
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _msgController,
                maxLines: 4,
                maxLength: 500,
                readOnly: _isSending,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: colors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Write a note',
                  hintStyle: TextStyle(color: colors.textMuted),
                  filled: true,
                  fillColor: colors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: colors.questBlue.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'To',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              if (recipientThreads.isEmpty)
                Text(
                  'No chats yet.',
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
                  onPressed:
                      !_isSending &&
                          _selectedRecipientUserId != null &&
                          _msgController.text.trim().isNotEmpty
                      ? _sendAnonymous
                      : null,
                  icon: const Icon(LucideIcons.send, size: 18),
                  label: Text(
                    _isSending ? 'Sending...' : 'Send',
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
