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
import 'package:quest/features/interaction/explore/data/mini_game_xp_guard.dart';
import 'package:quest/features/interaction/explore/presentation/games/online_game_invite_sheet.dart';
import 'package:quest/features/interaction/explore/presentation/games/game_realtime.dart';
import 'package:quest/features/interaction/explore/presentation/games/truth_or_dare_prompts.dart';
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
  final Random _rng = Random();
  final TextEditingController _customController = TextEditingController();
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
              _roundCompleted = false;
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
    super.dispose();
  }

  Future<void> _draw(_PromptKind kind) async {
    HapticFeedback.mediumImpact();
    final pool = kind == _PromptKind.truth ? _truths : _dares;
    String next = pool[_rng.nextInt(pool.length)];
    if (pool.length > 1 && next == _currentPrompt) {
      next = pool[(pool.indexOf(next) + 1) % pool.length];
    }
    await _setAndBroadcastPrompt(kind, next);
  }

  Future<void> _sendCustomPrompt(_PromptKind kind) async {
    final text = _customController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.mediumImpact();
    final sent = await _setAndBroadcastPrompt(kind, text);
    if (sent && mounted) {
      _customController.clear();
      FocusScope.of(context).unfocus();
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
      _roundCompleted = false;
      _isBroadcasting = false;
    });
    return true;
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
      _showMessage('Nice! Daily mini-game XP limit reached.');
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
    final accent = _kind == _PromptKind.truth
        ? colors.questBlue
        : colors.crimson;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Truth or Dare',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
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
              tooltip: 'Play online',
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
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _tier = tier;
                        final list =
                            _kind == _PromptKind.truth ? _truths : _dares;
                        _currentPrompt = list.first;
                      });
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
                        color: (_peerJoined ? Colors.green : colors.questBlue)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _peerJoined
                            ? 'With ${widget.peerName ?? "Friend"} • $_roundsCompleted rounds'
                            : _isConnected
                            ? 'Waiting for ${widget.peerName ?? "Friend"}…'
                            : 'Connecting…',
                        style: TextStyle(
                          color: _peerJoined
                              ? Colors.greenAccent
                              : colors.questBlue,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: double.infinity,
                    padding: const EdgeInsets.all(26),
                    decoration: BoxDecoration(color: colors.surface),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _kind == _PromptKind.truth ? 'TRUTH' : 'DARE',
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        _currentPrompt,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.questBlue,
                          side: BorderSide(
                            color: colors.questBlue.withValues(alpha: 0.45),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _roundCompleted ? null : _completeRound,
                        icon: const Icon(LucideIcons.sparkles, size: 15),
                        label: Text(_roundCompleted ? 'Done' : 'Complete'),
                      ),
                    ],
                  ),
                ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            // Custom typed prompt composer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      textCapitalization: TextCapitalization.sentences,
                      controller: _customController,
                      readOnly: _isBroadcasting,
                      inputFormatters: [LengthLimitingTextInputFormatter(280)],
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13.5,
                      ),
                      onSubmitted: (_) => _sendCustomPrompt(_kind),
                      decoration: InputDecoration(
                        hintText: 'Write your own',
                        hintStyle: TextStyle(
                          color: colors.textMuted,
                          fontSize: 13,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isBroadcasting
                        ? null
                        : () => _sendCustomPrompt(_PromptKind.truth),
                    child: Text(
                      'Truth',
                      style: TextStyle(
                        color: colors.questBlue,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isBroadcasting
                        ? null
                        : () => _sendCustomPrompt(_PromptKind.dare),
                    child: Text(
                      'Dare',
                      style: TextStyle(
                        color: colors.crimson,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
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
                      'Random Truth',
                      style: TextStyle(fontWeight: FontWeight.w700),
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
                      'Random Dare',
                      style: TextStyle(fontWeight: FontWeight.w700),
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
    );
  }
}
