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
import 'package:quest/features/interaction/explore/presentation/games/online_game_invite_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _PromptKind { truth, dare }

class TruthOrDareScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? peerUserId;
  final String? peerName;

  const TruthOrDareScreen({
    super.key,
    this.onlineSessionId,
    this.peerUserId,
    this.peerName,
  });

  bool get isOnlineMatch =>
      onlineSessionId != null && onlineSessionId!.isNotEmpty;

  @override
  ConsumerState<TruthOrDareScreen> createState() => _TruthOrDareScreenState();
}

class _TruthOrDareScreenState extends ConsumerState<TruthOrDareScreen> {
  static const _truths = [
    'What is one goal you have been putting off this week, and why?',
    'Who in your circle inspires you the most right now?',
    'What is the most spontaneous adventure you have ever said yes to?',
    'What habit has improved your daily routine the most this year?',
    'If you could master any skill overnight, what would it be?',
  ];

  static const _dares = [
    'Send a voice note hyping up a friend you have not talked to this week.',
    'Post a 7-second Story showing what is right in front of you.',
    'Do 15 jumping jacks or a 30-second plank right now.',
    'Share your current favorite song in a group chat.',
    'Step outside for 2 minutes of fresh air and take a photo of the sky.',
  ];

  _PromptKind _kind = _PromptKind.truth;
  String _currentPrompt = _truths.first;
  final Random _rng = Random();
  final TextEditingController _customController = TextEditingController();
  RealtimeChannel? _channel;
  bool _peerJoined = false;
  int _roundsCompleted = 0;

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
            final text = payload['text']?.toString();
            final kindStr = payload['kind']?.toString();
            if (text == null || text.isEmpty || !mounted) return;
            HapticFeedback.mediumImpact();
            setState(() {
              _peerJoined = true;
              _kind = kindStr == 'dare' ? _PromptKind.dare : _PromptKind.truth;
              _currentPrompt = text;
            });
          },
        )
        .onBroadcast(
          event: 'joined',
          callback: (_) {
            if (mounted && !_peerJoined) {
              setState(() => _peerJoined = true);
            }
          },
        )
        .subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        ch.sendBroadcastMessage(event: 'joined', payload: {});
      }
    });
    _channel = ch;
  }

  @override
  void dispose() {
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    _customController.dispose();
    super.dispose();
  }

  void _draw(_PromptKind kind) {
    HapticFeedback.mediumImpact();
    final pool = kind == _PromptKind.truth ? _truths : _dares;
    String next = pool[_rng.nextInt(pool.length)];
    if (pool.length > 1 && next == _currentPrompt) {
      next = pool[(pool.indexOf(next) + 1) % pool.length];
    }
    _setAndBroadcastPrompt(kind, next);
  }

  void _sendCustomPrompt(_PromptKind kind) {
    final text = _customController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.mediumImpact();
    _customController.clear();
    FocusScope.of(context).unfocus();
    _setAndBroadcastPrompt(kind, text);
  }

  void _setAndBroadcastPrompt(_PromptKind kind, String text) {
    setState(() {
      _kind = kind;
      _currentPrompt = text;
    });
    if (widget.isOnlineMatch) {
      _channel?.sendBroadcastMessage(
        event: 'prompt',
        payload: {'kind': kind.name, 'text': text},
      );
    }
  }

  void _completeRound() {
    HapticFeedback.heavyImpact();
    setState(() => _roundsCompleted++);
    ref.read(userProvider.notifier).addXp(10);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Round completed! +10 XP earned'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(milliseconds: 1200),
      ),
    );
  }

  Future<void> _startLiveCall({required bool video}) async {
    final peerId = widget.peerUserId;
    if (peerId == null || peerId.isEmpty) return;
    HapticFeedback.mediumImpact();
    try {
      final session = await ref.read(callControllerProvider.notifier).startCall(
            calleeId: peerId,
            callType: video ? CallType.video : CallType.audio,
          );
      if (mounted) {
        context.push('/call/${session.id}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start call: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent =
        _kind == _PromptKind.truth ? colors.questBlue : colors.crimson;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          widget.isOnlineMatch ? 'Truth or Dare Online' : 'Truth or Dare',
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
              tooltip: 'Voice Call',
              icon: Icon(LucideIcons.phone, color: colors.questBlue, size: 19),
              onPressed: () => _startLiveCall(video: false),
            ),
            IconButton(
              tooltip: 'Video Call',
              icon: Icon(LucideIcons.video, color: colors.questBlue, size: 20),
              onPressed: () => _startLiveCall(video: true),
            ),
          ] else
            IconButton(
              tooltip: 'Play Online with Friend',
              icon:
                  Icon(LucideIcons.userPlus, color: colors.questBlue, size: 20),
              onPressed: () => OnlineGameInviteSheet.show(
                context,
                gameTitle: 'Truth or Dare',
                gameSlug: 'truth-or-dare',
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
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
                            ? 'Live with ${widget.peerName ?? "Friend"} • $_roundsCompleted rounds'
                            : 'Waiting for ${widget.peerName ?? "Friend"}…',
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
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: double.infinity,
                  padding: const EdgeInsets.all(26),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.65),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.16),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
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
                        onPressed: _completeRound,
                        icon: const Icon(LucideIcons.sparkles, size: 15),
                        label: const Text('Completed (+10 XP)'),
                      ),
                    ],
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
                      controller: _customController,
                      style: TextStyle(color: colors.textPrimary, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Type your own Truth or Dare…',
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
                    onPressed: () => _sendCustomPrompt(_PromptKind.truth),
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
                    onPressed: () => _sendCustomPrompt(_PromptKind.dare),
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
                    onPressed: () => _draw(_PromptKind.truth),
                    icon: const Icon(LucideIcons.messageCircleQuestion, size: 18),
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
                    onPressed: () => _draw(_PromptKind.dare),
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
    );
  }
}
