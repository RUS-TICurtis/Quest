import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

enum _PromptKind { truth, dare }

class TruthOrDareScreen extends StatefulWidget {
  const TruthOrDareScreen({super.key});

  @override
  State<TruthOrDareScreen> createState() => _TruthOrDareScreenState();
}

class _TruthOrDareScreenState extends State<TruthOrDareScreen> {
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

  void _draw(_PromptKind kind) {
    HapticFeedback.mediumImpact();
    final pool = kind == _PromptKind.truth ? _truths : _dares;
    String next = pool[_rng.nextInt(pool.length)];
    if (pool.length > 1 && next == _currentPrompt) {
      next = pool[(pool.indexOf(next) + 1) % pool.length];
    }
    setState(() {
      _kind = kind;
      _currentPrompt = next;
    });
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
          'Truth or Dare',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: double.infinity,
                  padding: const EdgeInsets.all(28),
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
                        offset: const Offset(0, 10),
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
                            fontSize: 12,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        _currentPrompt,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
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
                    icon: const Icon(LucideIcons.messageCircleQuestionMark, size: 18),
                    label: const Text(
                      'Truth',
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
                      'Dare',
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
