import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/explore/data/mini_game_xp_guard.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/game_session_header_bar.dart';

/// Fast Best-of-5 Rock-Paper-Scissors mini-game.
class RockPaperScissorsScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? peerName;
  final bool isSpectator;

  const RockPaperScissorsScreen({
    super.key,
    this.onlineSessionId,
    this.peerName,
    this.isSpectator = false,
  });

  @override
  ConsumerState<RockPaperScissorsScreen> createState() =>
      _RockPaperScissorsScreenState();
}

class _RockPaperScissorsScreenState
    extends ConsumerState<RockPaperScissorsScreen> {
  static const _moves = ['Rock', 'Paper', 'Scissors'];
  static const _emojis = {'Rock': '🪨', 'Paper': '📄', 'Scissors': '✂️'};

  int _myScore = 0;
  int _aiScore = 0;
  String? _myMove;
  String? _aiMove;
  String _result = 'Pick your move';

  Future<void> _play(String move) async {
    HapticFeedback.mediumImpact();
    final ai = _moves[Random().nextInt(3)];
    String outcome;
    if (move == ai) {
      outcome = 'Draw!';
    } else if ((move == 'Rock' && ai == 'Scissors') ||
        (move == 'Paper' && ai == 'Rock') ||
        (move == 'Scissors' && ai == 'Paper')) {
      outcome = 'You win the round!';
      _myScore++;
    } else {
      outcome = 'Computer wins the round';
      _aiScore++;
    }

    setState(() {
      _myMove = move;
      _aiMove = ai;
      _result = outcome;
    });

    if (_myScore == 3) {
      final xp = await MiniGameXpGuard.claimXp(10);
      if (xp > 0 && mounted) {
        ref.read(userProvider.notifier).addXp(xp);
      }
    }
  }

  void _reset() {
    HapticFeedback.lightImpact();
    setState(() {
      _myScore = 0;
      _aiScore = 0;
      _myMove = null;
      _aiMove = null;
      _result = 'Pick your move';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        title: const Text('Rock Paper Scissors', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Reset',
            icon: const Icon(LucideIcons.rotateCcw, size: 20),
            onPressed: _reset,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GameSessionHeaderBar(
                sessionId: widget.onlineSessionId,
                gameTitle: 'Rock Paper Scissors',
                gameSlug: 'rps',
                peerName: widget.peerName,
                isSpectator: widget.isSpectator,
              ),
              Text(
                'You $_myScore  —  $_aiScore AI',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 28),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _MoveDisplay(label: 'You', emoji: _emojis[_myMove] ?? '❔'),
                  _MoveDisplay(label: 'AI', emoji: _emojis[_aiMove] ?? '❔'),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                _result,
                style: TextStyle(
                  color: colors.questBlue,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 36),
              Row(
                children: _moves.map((m) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.surface,
                          foregroundColor: colors.textPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: colors.border),
                          ),
                        ),
                        onPressed: () => _play(m),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_emojis[m]!, style: const TextStyle(fontSize: 26)),
                            const SizedBox(height: 6),
                            Text(m, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoveDisplay extends StatelessWidget {
  final String label;
  final String emoji;
  const _MoveDisplay({required this.label, required this.emoji});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      children: [
        Container(
          width: 92,
          height: 92,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.border),
          ),
          child: Text(emoji, style: const TextStyle(fontSize: 42)),
        ),
        const SizedBox(height: 8),
        Text(label, style: TextStyle(color: colors.textMuted, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
