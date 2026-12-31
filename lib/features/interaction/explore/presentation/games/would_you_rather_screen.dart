import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/identity/profile/data/user_provider.dart';
import 'package:quest/features/interaction/explore/data/mini_game_xp_guard.dart';
import 'package:quest/features/interaction/explore/presentation/games/widgets/game_session_header_bar.dart';

/// Social "Would You Rather / Hot Takes" dilemma mini-game.
class WouldYouRatherScreen extends ConsumerStatefulWidget {
  final String? onlineSessionId;
  final String? peerName;
  final bool isSpectator;

  const WouldYouRatherScreen({
    super.key,
    this.onlineSessionId,
    this.peerName,
    this.isSpectator = false,
  });

  @override
  ConsumerState<WouldYouRatherScreen> createState() =>
      _WouldYouRatherScreenState();
}

class _WouldYouRatherScreenState extends ConsumerState<WouldYouRatherScreen> {
  static const _dilemmas = [
    (a: 'Always know when someone is lying', b: 'Always get away with any lie', pctA: 68),
    (a: 'Travel anywhere in the world for free', b: 'Eat at any restaurant for free forever', pctA: 62),
    (a: 'No phone for 30 days', b: 'No music for 6 months', pctA: 54),
    (a: 'Live in a cabin in the mountains', b: 'Live in a penthouse in the city', pctA: 47),
    (a: 'Speak every language fluently', b: 'Play every musical instrument', pctA: 79),
    (a: 'Only hang out 1-on-1 forever', b: 'Only hang out in groups of 5+', pctA: 64),
    (a: 'Wake up at 5 AM energized every day', b: 'Never need more than 4 hours of sleep', pctA: 73),
    (a: 'Relive your favorite weekend once a year', b: 'Skip every Monday for life', pctA: 58),
  ];

  int _index = 0;
  int? _picked; // 0 = A, 1 = B
  int _answered = 0;

  Future<void> _vote(int choice) async {
    if (_picked != null) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _picked = choice;
      _answered++;
    });
    if (_answered == 3) {
      final xp = await MiniGameXpGuard.claimXp(10);
      if (xp > 0 && mounted) {
        ref.read(userProvider.notifier).addXp(xp);
      }
    }
  }

  void _next() {
    HapticFeedback.selectionClick();
    setState(() {
      _index = (_index + 1) % _dilemmas.length;
      _picked = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final item = _dilemmas[_index];
    final pctB = 100 - item.pctA;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        title: const Text('Would You Rather', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              GameSessionHeaderBar(
                sessionId: widget.onlineSessionId,
                gameTitle: 'Would You Rather',
                gameSlug: 'would-you-rather',
                peerName: widget.peerName,
                isSpectator: widget.isSpectator,
              ),
              Text(
                'Question ${_index + 1} of ${_dilemmas.length}',
                style: TextStyle(color: colors.textMuted, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: _ChoiceTile(
                  label: item.a,
                  accent: colors.questBlue,
                  percent: _picked != null ? item.pctA : null,
                  selected: _picked == 0,
                  onTap: () => _vote(0),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'OR',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
              Expanded(
                child: _ChoiceTile(
                  label: item.b,
                  accent: const Color(0xFFEC4899),
                  percent: _picked != null ? pctB : null,
                  selected: _picked == 1,
                  onTap: () => _vote(1),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _next,
                  icon: const Icon(LucideIcons.arrowRight, size: 18),
                  label: Text(_picked == null ? 'Skip' : 'Next Dilemma'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  final String label;
  final Color accent;
  final int? percent;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceTile({
    required this.label,
    required this.accent,
    required this.percent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.2) : colors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? accent : colors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            ),
            if (percent != null) ...[
              const SizedBox(height: 14),
              Text(
                '$percent% chose this',
                style: TextStyle(
                  color: accent,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
