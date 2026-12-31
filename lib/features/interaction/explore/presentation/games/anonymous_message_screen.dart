import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/core/widgets/app_avatar.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/explore/data/anonymous_inbox_note.dart';
import 'package:quest/features/interaction/explore/data/anonymous_inbox_repository.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/ngl_inbox_note_card.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/ngl_link_parser.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/ngl_recipient_picker.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/ngl_share_link_sheet.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/quest_ngl_share_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AnonymousMessageScreen extends ConsumerStatefulWidget {
  final String? initialRecipientUserId;
  final String? initialRecipientHandle;

  const AnonymousMessageScreen({
    super.key,
    this.initialRecipientUserId,
    this.initialRecipientHandle,
  });

  @override
  ConsumerState<AnonymousMessageScreen> createState() =>
      _AnonymousMessageScreenState();
}

class _AnonymousMessageScreenState
    extends ConsumerState<AnonymousMessageScreen> {
  static const _inboxEnabledKey = 'quest_anonymous_inbox_enabled';
  static const _icebreakers = [
    'What is one thing you have always wanted to tell me?',
    'What was your first impression of me?',
    'Describe me in 3 words.',
    'What is a memory with me you still laugh about?',
    'What song reminds you of me?',
    'Drop an honest compliment or hot take.',
  ];

  final TextEditingController _msgController = TextEditingController();
  final math.Random _rng = math.Random();
  late final AnonymousInboxRepository _inboxRepository;
  NglRecipient? _selectedRecipient;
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
    if (widget.initialRecipientUserId != null &&
        widget.initialRecipientUserId!.isNotEmpty) {
      _selectedRecipient = NglRecipient(
        userId: widget.initialRecipientUserId!,
        displayName: widget.initialRecipientHandle ?? 'Recipient',
        handle: widget.initialRecipientHandle,
      );
    }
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
        final existing = byId[note.id];
        byId[note.id] = existing == null
            ? note
            : note.copyWith(
                isRead: existing.isRead || note.isRead,
                replyText: note.replyText ?? existing.replyText,
              );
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
    final targetUserId = _selectedRecipient?.userId;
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

  void _shuffleIcebreaker() {
    HapticFeedback.selectionClick();
    final current = _msgController.text.trim();
    var pick = _icebreakers[_rng.nextInt(_icebreakers.length)];
    if (pick == current && _icebreakers.length > 1) {
      pick = _icebreakers[(_icebreakers.indexOf(pick) + 1) % _icebreakers.length];
    }
    _msgController.text = pick;
    setState(() {});
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  String? _resolveShareHandle() {
    final profileHandle = ref.read(userProvider).value?.username?.trim();
    if (profileHandle != null && profileHandle.isNotEmpty) {
      return profileHandle;
    }
    final metaHandle = Supabase
        .instance.client.auth.currentUser?.userMetadata?['username']
        ?.toString()
        .trim();
    if (metaHandle != null && metaHandle.isNotEmpty) {
      return metaHandle;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final unreadCount = _inboxNotes.where((n) => !n.isRead).length;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Quest NGL',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: _inboxActive ? 'Pause inbox' : 'Resume inbox',
            icon: Icon(
              _inboxActive ? LucideIcons.bell : LucideIcons.bellOff,
              size: 20,
              color: _inboxActive ? colors.questBlue : colors.textMuted,
            ),
            onPressed: () => _toggleInbox(!_inboxActive),
          ),
          IconButton(
            tooltip: 'Share link',
            icon: const Icon(LucideIcons.share2, size: 20),
            onPressed: () {
              final handle = _resolveShareHandle();
              if (handle == null) {
                _showMessage(
                  'Set a username in your profile to share your link.',
                );
                return;
              }
              NglShareLinkSheet.show(
                context: context,
                link: buildQuestNglLink(handle),
              );
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ChoiceChip(
                  label: const Text('Send'),
                  selected: !_showInbox,
                  selectedColor: colors.questBlue,
                  labelStyle: TextStyle(
                    color: !_showInbox ? Colors.white : colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  onSelected: (_) => setState(() => _showInbox = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(
                    unreadCount > 0
                        ? 'Inbox ($unreadCount new)'
                        : 'Inbox (${_inboxNotes.length})',
                  ),
                  selected: _showInbox,
                  selectedColor: colors.questBlue,
                  labelStyle: TextStyle(
                    color: _showInbox ? Colors.white : colors.textPrimary,
                    fontWeight: FontWeight.w700,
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
                          final isUnread = !note.isRead;
                          return NglInboxNoteCard(
                            note: note,
                            relativeTime: _relativeTime(note.sentAt),
                            onTap: () {
                              if (isUnread) {
                                setState(() {
                                  _inboxNotes[i] = note.copyWith(isRead: true);
                                });
                                unawaited(_persistNotes());
                                unawaited(_inboxRepository.markRead(note.id));
                              }
                              QuestNglShareCardSheet.show(
                                context: context,
                                messageBody: note.text,
                                initialReply: note.replyText,
                                onReplySaved: (reply) async {
                                  await _inboxRepository.replyToNote(
                                    noteId: note.id,
                                    replyText: reply,
                                  );
                                  if (mounted) {
                                    setState(() {
                                      final idx = _inboxNotes.indexWhere(
                                        (n) => n.id == note.id,
                                      );
                                      if (idx != -1) {
                                        _inboxNotes[idx] = _inboxNotes[idx]
                                            .copyWith(
                                              isRead: true,
                                              replyText: reply,
                                            );
                                      }
                                    });
                                    unawaited(_persistNotes());
                                  }
                                },
                              );
                            },
                          );
                        },
                      ),
              )
            else
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Clean flat tonal composer (Quest colors, no nested card or focus highlight)
                      Container(
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 6, 6),
                              child: Row(
                                children: [
                                  AppAvatar(
                                    name: _selectedRecipient?.displayName ??
                                        'Anonymous',
                                    avatarUrl: _selectedRecipient?.avatarUrl,
                                    radius: 14,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _selectedRecipient != null
                                          ? (_selectedRecipient!
                                                      .handle?.isNotEmpty ==
                                                  true
                                              ? '@${_selectedRecipient!.handle}'
                                              : _selectedRecipient!.displayName)
                                          : 'Anonymous note',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Random prompt',
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(
                                      LucideIcons.dices,
                                      color: colors.questBlue,
                                      size: 19,
                                    ),
                                    onPressed: _isSending
                                        ? null
                                        : _shuffleIcebreaker,
                                  ),
                                ],
                              ),
                            ),
                            Divider(
                              height: 0.5,
                              thickness: 0.5,
                              color: colors.border.withValues(alpha: 0.45),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                              child: TextField(
                                textCapitalization:
                                    TextCapitalization.sentences,
                                controller: _msgController,
                                maxLines: 14,
                                minLines: 7,
                                maxLength: 500,
                                readOnly: _isSending,
                                onChanged: (_) => setState(() {}),
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 15.5,
                                  height: 1.4,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Write a note...',
                                  hintStyle:
                                      TextStyle(color: colors.textMuted),
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'To',
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      NglRecipientPicker(
                        selected: _selectedRecipient,
                        initialHandle: widget.initialRecipientHandle,
                        onSelected: (recipient) =>
                            setState(() => _selectedRecipient = recipient),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.questBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed:
                              !_isSending &&
                                  _selectedRecipient != null &&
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
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
