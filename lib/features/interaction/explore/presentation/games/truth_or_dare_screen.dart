import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_provider.dart';
import 'package:quest/features/interaction/explore/data/game_session_provider.dart';
import 'package:quest/features/interaction/explore/data/mini_game_xp_guard.dart';
import 'package:quest/features/interaction/explore/presentation/games/online_game_invite_sheet.dart';
import 'package:quest/features/interaction/explore/presentation/games/game_realtime.dart';
import 'package:quest/features/interaction/explore/presentation/games/truth_or_dare_prompts.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/tod_link_parser.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/tod_prompt_card.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/tod_reply_dialog.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/tod_share_card_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _PromptKind { truth, dare }

class TruthOrDareScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? inviteId;
  final String? peerUserId;
  final String? peerName;

  const TruthOrDareScreen({
    super.key,
    this.onlineSessionId,
    this.inviteId,
    this.peerUserId,
    this.peerName,
  });

  bool get isOnlineMatch =>
      onlineSessionId != null && onlineSessionId!.isNotEmpty;

  @override
  ConsumerState<TruthOrDareScreen> createState() => _TruthOrDareScreenState();
}

class _TruthOrDareScreenState extends ConsumerState<TruthOrDareScreen> {
  TruthOrDareTier _tier = TruthOrDareTier.chill;
  List<String> get _truths => truthPromptPacks[_tier]!;
  List<String> get _dares => darePromptPacks[_tier]!;

  _PromptKind _kind = _PromptKind.truth;
  String _currentPrompt = truthPromptPacks[TruthOrDareTier.chill]!.first;
  String? _currentResponse;
  final Random _rng = Random();
  final TextEditingController _customController = TextEditingController();
  final FocusNode _cardEditFocusNode = FocusNode();
  bool _isEditingCard = false;
  RealtimeChannel? _channel;
  bool _peerJoined = false;
  bool _isConnected = false;
  bool _isBroadcasting = false;
  bool _roundCompleted = false;
  bool _inviteCompletionSent = false;
  int _roundsCompleted = 0;
  Timer? _joinAnnouncementTimer;

  @override
  void initState() {
    super.initState();
    if (widget.isOnlineMatch) {
      _joinOnlineChannel();
    }
  }

  void _joinOnlineChannel() {
    final sessionId = widget.onlineSessionId;
    if (sessionId == null || sessionId.isEmpty) return;
    final ch = Supabase.instance.client.channel('quest_game_tod_$sessionId');
    ch
        .onBroadcast(
          event: 'prompt',
          callback: (payload) {
            final text = payload['text']?.toString().trim();
            final kindStr = payload['kind']?.toString();
            if (text == null ||
                text.isEmpty ||
                text.length > 280 ||
                (kindStr != 'truth' && kindStr != 'dare') ||
                !mounted) {
              return;
            }
            HapticFeedback.mediumImpact();
            setState(() {
              _peerJoined = true;
              _joinAnnouncementTimer?.cancel();
              _joinAnnouncementTimer = null;
              _kind = kindStr == 'dare' ? _PromptKind.dare : _PromptKind.truth;
              _currentPrompt = text;
              _currentResponse = null;
              _roundCompleted = false;
            });
          },
        )
        .onBroadcast(
          event: 'response',
          callback: (payload) {
            final text = payload['text']?.toString().trim();
            if (text == null || text.isEmpty || text.length > 280 || !mounted) {
              return;
            }
            HapticFeedback.lightImpact();
            setState(() {
              _peerJoined = true;
              _currentResponse = text;
            });
          },
        )
        .onBroadcast(
          event: 'joined',
          callback: (_) {
            if (!mounted) return;
            if (!_peerJoined) {
              setState(() {
                _peerJoined = true;
                _joinAnnouncementTimer?.cancel();
                _joinAnnouncementTimer = null;
              });
            }
            unawaited(_broadcast(event: 'joined_ack', payload: {}));
          },
        )
        .onBroadcast(
          event: 'joined_ack',
          callback: (_) {
            if (mounted && !_peerJoined) {
              setState(() {
                _peerJoined = true;
                _joinAnnouncementTimer?.cancel();
                _joinAnnouncementTimer = null;
              });
            }
          },
        )
        .onBroadcast(
          event: 'round_completed',
          callback: (_) {
            if (!mounted || _roundCompleted) return;
            setState(() {
              _roundsCompleted++;
              _roundCompleted = true;
            });
          },
        )
        .subscribe((status, _) {
          if (!mounted) return;
          if (status == RealtimeSubscribeStatus.subscribed) {
            setState(() => _isConnected = true);
            _announceOnlineJoin();
          } else if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut ||
              status == RealtimeSubscribeStatus.closed) {
            setState(() => _isConnected = false);
            _showMessage("Couldn't connect. Try again.");
          }
        });
    _channel = ch;
  }

  void _announceOnlineJoin() {
    Future<void> announce() async {
      try {
        await sendGameBroadcast(_channel, event: 'joined', payload: {});
      } catch (error) {
        debugPrint('[TruthOrDareScreen] Join notice error: $error');
      }
    }

    unawaited(announce());
    _joinAnnouncementTimer?.cancel();
    _joinAnnouncementTimer = Timer.periodic(const Duration(seconds: 3), (
      timer,
    ) {
      if (!mounted || _peerJoined) {
        timer.cancel();
        _joinAnnouncementTimer = null;
      } else {
        unawaited(announce());
      }
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _broadcast({
    required String event,
    required Map<String, dynamic> payload,
  }) async {
    try {
      await sendGameBroadcast(_channel, event: event, payload: payload);
      return true;
    } catch (error) {
      debugPrint('[TruthOrDareScreen] Game update error: $error');
      if (mounted) _showMessage("Couldn't send that. Try again.");
      return false;
    }
  }

  @override
  void dispose() {
    _joinAnnouncementTimer?.cancel();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    _customController.dispose();
    _cardEditFocusNode.dispose();
    super.dispose();
  }

  void _enterCardEdit() {
    HapticFeedback.selectionClick();
    _customController.clear();
    setState(() => _isEditingCard = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cardEditFocusNode.requestFocus();
    });
  }

  void _cancelCardEdit() {
    HapticFeedback.selectionClick();
    _customController.clear();
    _cardEditFocusNode.unfocus();
    setState(() => _isEditingCard = false);
  }

  Future<void> _drawRandom() async {
    final kind = _rng.nextBool() ? _PromptKind.truth : _PromptKind.dare;
    await _draw(kind);
  }

  Future<void> _draw(_PromptKind kind) async {
    HapticFeedback.mediumImpact();
    if (_isEditingCard) {
      _cardEditFocusNode.unfocus();
      setState(() => _isEditingCard = false);
    }
    final pool = kind == _PromptKind.truth ? _truths : _dares;
    String next = pool[_rng.nextInt(pool.length)];
    if (pool.length > 1 && next == _currentPrompt) {
      next = pool[(pool.indexOf(next) + 1) % pool.length];
    }
    await _setAndBroadcastPrompt(kind, next);
  }

  Future<void> _sendCustomPrompt(_PromptKind kind) async {
    final text = _customController.text.trim();
    if (text.isEmpty) {
      _cancelCardEdit();
      return;
    }
    HapticFeedback.mediumImpact();
    final sent = await _setAndBroadcastPrompt(kind, text);
    if (sent && mounted) {
      _customController.clear();
      _cardEditFocusNode.unfocus();
      setState(() => _isEditingCard = false);
    }
  }

  Future<bool> _setAndBroadcastPrompt(_PromptKind kind, String text) async {
    if (_isBroadcasting) return false;
    if (widget.isOnlineMatch) {
      if (!_peerJoined) {
        _showMessage('Waiting for your friend.');
        return false;
      }
      setState(() => _isBroadcasting = true);
      final sent = await _broadcast(
        event: 'prompt',
        payload: {'kind': kind.name, 'text': text},
      );
      if (!sent || !mounted) {
        if (mounted) setState(() => _isBroadcasting = false);
        return false;
      }
    }
    setState(() {
      _kind = kind;
      _currentPrompt = text;
      _currentResponse = null;
      _roundCompleted = false;
      _isBroadcasting = false;
    });
    return true;
  }

  Future<void> _openReplyDialog() async {
    if (!widget.isOnlineMatch || _isBroadcasting) return;
    if (!_peerJoined) {
      _showMessage('Waiting for your friend.');
      return;
    }
    final reply = await showTodReplyDialog(context);
    if (reply == null || reply.isEmpty || !mounted) return;
    setState(() => _isBroadcasting = true);
    final sent = await _broadcast(
      event: 'response',
      payload: {'text': reply},
    );
    if (!mounted) return;
    setState(() {
      _isBroadcasting = false;
      if (sent) _currentResponse = reply;
    });
  }

  Future<void> _completeRound() async {
    if (_roundCompleted) return;
    if (widget.isOnlineMatch && !_peerJoined) {
      _showMessage('Waiting for your friend.');
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() {
      _roundsCompleted++;
      _roundCompleted = true;
    });
    if (widget.isOnlineMatch) {
      unawaited(_broadcast(event: 'round_completed', payload: {}));
    }
    final granted = await MiniGameXpGuard.claimXp(10);
    if (!mounted) return;
    if (granted > 0) {
      ref.read(userProvider.notifier).addXp(granted);
      _showMessage('Nice! +$granted XP');
    } else {
      _showMessage('Daily XP limit reached.');
    }
    _completeInvite();
  }

  void _completeInvite() {
    final inviteId = widget.inviteId;
    if (inviteId == null || _inviteCompletionSent) return;
    _inviteCompletionSent = true;
    unawaited(() async {
      try {
        await Supabase.instance.client.rpc(
          'complete_game_invite',
          params: {'p_invite_id': inviteId},
        );
      } catch (error) {
        debugPrint('[TruthOrDareScreen] Complete invite failed: $error');
      }
    }());
  }

  Future<void> _startLiveCall({required bool video}) async {
    final peerId = widget.peerUserId;
    if (peerId == null || peerId.isEmpty) return;
    HapticFeedback.mediumImpact();
    try {
      final session = await ref
          .read(callControllerProvider.notifier)
          .startCall(
            calleeId: peerId,
            callType: video ? CallType.video : CallType.audio,
          );
      if (widget.onlineSessionId != null &&
          widget.onlineSessionId!.isNotEmpty) {
        unawaited(
          ref.read(gameSessionRepositoryProvider).setCallPresence(
                sessionId: widget.onlineSessionId!,
                callId: session.id,
                inCall: true,
              ),
        );
      }
      if (mounted) {
        context.push('/call/${session.id}');
      }
    } catch (e) {
      debugPrint('[TruthOrDareScreen] Call error: $e');
      if (mounted) {
        _showMessage("Couldn't start the call. Try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isTruth = _kind == _PromptKind.truth;
    final roundWord = _roundsCompleted == 1 ? 'round' : 'rounds';

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyT): () {
          if (!_isBroadcasting && !_isEditingCard) _draw(_PromptKind.truth);
        },
        const SingleActivator(LogicalKeyboardKey.keyD): () {
          if (!_isBroadcasting && !_isEditingCard) _draw(_PromptKind.dare);
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_isEditingCard) _cancelCardEdit();
        },
      },
      child: Scaffold(
        backgroundColor: colors.background,
        floatingActionButton: _isEditingCard
            ? null
            : Padding(
                padding: const EdgeInsets.only(bottom: 64),
                child: FloatingActionButton(
                  tooltip: 'Write on card',
                  backgroundColor: isTruth ? colors.questBlue : colors.crimson,
                  foregroundColor: Colors.white,
                  onPressed: _isBroadcasting ? null : _enterCardEdit,
                  child: const Icon(LucideIcons.penLine, size: 22),
                ),
              ),
        appBar: AppBar(
          backgroundColor: colors.background,
          elevation: 0,
          title: Text(
            'Truth or Dare',
            style: TextStyle(
              color: colors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Share',
              icon: Icon(LucideIcons.share2, color: colors.textPrimary, size: 19),
              onPressed: () => TodShareCardSheet.show(
                context: context,
                isTruth: isTruth,
                prompt: _currentPrompt,
                shareLink: buildTruthOrDareLink(
                  sessionId: widget.onlineSessionId,
                  inviteId: widget.inviteId,
                  peerName: widget.peerName,
                ),
              ),
            ),
            if (widget.isOnlineMatch &&
                widget.peerUserId != null &&
                widget.peerUserId!.isNotEmpty) ...[
              IconButton(
                tooltip: 'Voice call',
                icon: Icon(LucideIcons.phone, color: colors.questBlue, size: 19),
                onPressed: () => _startLiveCall(video: false),
              ),
              IconButton(
                tooltip: 'Video call',
                icon: Icon(LucideIcons.video, color: colors.questBlue, size: 20),
                onPressed: () => _startLiveCall(video: true),
              ),
            ] else
              IconButton(
                tooltip: 'Invite friend',
                icon: Icon(
                  LucideIcons.userPlus,
                  color: colors.questBlue,
                  size: 20,
                ),
                onPressed: () => OnlineGameInviteSheet.show(
                  context,
                  gameTitle: 'Truth or Dare',
                  gameSlug: 'truth-or-dare',
                ),
              ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: TruthOrDareTier.values.map((tier) {
                      final selected = _tier == tier;
                      final label = switch (tier) {
                        TruthOrDareTier.chill => 'Chill',
                        TruthOrDareTier.deep => 'Deep',
                        TruthOrDareTier.bold => 'Bold',
                      };
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: selected,
                          selectedColor: colors.questBlue,
                          labelStyle: TextStyle(
                            color:
                                selected ? Colors.white : colors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            final nextList = _kind == _PromptKind.truth
                                ? truthPromptPacks[tier]!
                                : darePromptPacks[tier]!;
                            if (widget.isOnlineMatch) {
                              setState(() => _tier = tier);
                              unawaited(
                                _setAndBroadcastPrompt(_kind, nextList.first),
                              );
                            } else {
                              setState(() {
                                _tier = tier;
                                _currentPrompt = nextList.first;
                                _currentResponse = null;
                                _roundCompleted = false;
                              });
                            }
                          },
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  if (widget.isOnlineMatch)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: (_peerJoined
                                      ? colors.emerald
                                      : colors.questBlue)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _peerJoined
                                  ? '${widget.peerName ?? "Friend"} • $_roundsCompleted $roundWord'
                                  : _isConnected
                                  ? 'Waiting for ${widget.peerName ?? "Friend"}…'
                                  : 'Connecting…',
                              style: TextStyle(
                                color: _peerJoined
                                    ? colors.emerald
                                    : colors.questBlue,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        child: TodPromptCard(
                          isTruth: isTruth,
                          prompt: _currentPrompt,
                          roundCompleted: _roundCompleted,
                          isEditing: _isEditingCard,
                          isOnline: widget.isOnlineMatch,
                          isBroadcasting: _isBroadcasting,
                          responseText: _currentResponse,
                          editController: _customController,
                          editFocusNode: _cardEditFocusNode,
                          onCompleteRound: _completeRound,
                          onReply: _openReplyDialog,
                          onRandomize: _drawRandom,
                          onToggleKind: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _kind = isTruth
                                  ? _PromptKind.dare
                                  : _PromptKind.truth;
                            });
                          },
                          onSubmitEdit: () => _sendCustomPrompt(_kind),
                          onCancelEdit: _cancelCardEdit,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.questBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: _isBroadcasting
                              ? null
                              : () => _draw(_PromptKind.truth),
                          icon: const Icon(
                            LucideIcons.messageCircleQuestion,
                            size: 18,
                          ),
                          label: const Text(
                            'Truth',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.crimson,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: _isBroadcasting
                              ? null
                              : () => _draw(_PromptKind.dare),
                          icon: const Icon(LucideIcons.flame, size: 18),
                          label: const Text(
                            'Dare',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
